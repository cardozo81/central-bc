using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.RegularExpressions;
using System.Threading;

namespace CentralBC.Comparator {
    public sealed class WordTableMatch {
        public WordBlockPair[] Cells {get;internal set;}
        public int[] OtherA {get;internal set;}
        public int[] OtherB {get;internal set;}
        public string[] Diagnostics {get;internal set;}
        public WordTableOrder[] Orders {get;internal set;}
        public Dictionary<string,string> RebasedTables {get;internal set;}
    }

    public sealed class WordTableOrder {
        public string Location {get;internal set;}
        public string A {get;internal set;}
        public string B {get;internal set;}
    }

    public static class WordTableAlignment {
        private static readonly Regex CellPath=new Regex(@" / Tabela (\d+) / Linha (\d+) / Coluna (\d+) / parágrafo ",RegexOptions.CultureInvariant);
        private const int AxisBudget=100000, MaxPostings=64;

        private sealed class Cell {
            public string Text,Geometry;
            public readonly List<int> Blocks=new List<int>();
        }
        private sealed class Table {
            public string Location,Region;
            public int Number;
            public readonly SortedDictionary<int,SortedDictionary<int,Cell>> Rows=new SortedDictionary<int,SortedDictionary<int,Cell>>();
            public SortedDictionary<int,SortedDictionary<int,Cell>> Columns(){
                var columns=new SortedDictionary<int,SortedDictionary<int,Cell>>();
                foreach(var row in Rows)foreach(var cell in row.Value){
                    SortedDictionary<int,Cell> column;
                    if(!columns.TryGetValue(cell.Key,out column))columns.Add(cell.Key,column=new SortedDictionary<int,Cell>());
                    column.Add(row.Key,cell.Value);
                }
                return columns;
            }
        }

        public static WordTableMatch Compare(string[] locationsA,string[] storiesA,string[] textsA,string[] geometryA,
            string[] locationsB,string[] storiesB,string[] textsB,string[] geometryB,CancellationToken token){
            var otherA=new List<int>();var otherB=new List<int>();
            var pairs=new List<WordBlockPair>();var diagnostics=new List<string>();var orders=new List<WordTableOrder>();
            var movedA=new HashSet<int>();var movedB=new HashSet<int>();
            var rolesA=locationsA.Select(location=>CellPath.IsMatch(location)?"cell":"paragraph").ToArray();
            var rolesB=locationsB.Select(location=>CellPath.IsMatch(location)?"cell":"paragraph").ToArray();
            KeepMovesAcrossBoundary(storiesA,textsA,rolesA,storiesB,textsB,rolesB,movedA,movedB,pairs,token);
            var left=ReadTables(locationsA,textsA,geometryA,otherA,movedA,token);
            var right=ReadTables(locationsB,textsB,geometryB,otherB,movedB,token);
            var rebasedTables=new Dictionary<string,string>(StringComparer.Ordinal);
            var regions=left.Select(t=>t.Region).Union(right.Select(t=>t.Region),StringComparer.Ordinal).OrderBy(x=>x,StringComparer.Ordinal);
            var byRegionA=left.ToLookup(t=>t.Region,StringComparer.Ordinal);
            var byRegionB=right.ToLookup(t=>t.Region,StringComparer.Ordinal);
            foreach(string region in regions){
                token.ThrowIfCancellationRequested();
                var a=byRegionA[region].ToDictionary(t=>t.Number);
                var b=byRegionB[region].ToDictionary(t=>t.Number);
                var axisA=TableAxis(a.Values);var axisB=TableAxis(b.Values);
                bool limited;
                var matched=MatchAxis(axisA,axisB,null,token,out limited);
                FillStableAxis(axisA,axisB,matched,!limited);
                if(limited || (matched.Count<Math.Min(a.Count,b.Count) && !axisA.Keys.SequenceEqual(axisB.Keys)))
                    diagnostics.Add(region+": correspondência indeterminada entre tabelas.");
                AddOrder(region+" / Ordem de tabelas",matched,orders);
                var used=new HashSet<int>(matched.Values);
                foreach(var entry in a.OrderBy(t=>t.Key)){
                    int number;
                    if(!matched.TryGetValue(entry.Key,out number)){AddUnmatched(entry.Value,null,pairs);continue;}
                    Table counterpart=b[number];
                    rebasedTables.Add(counterpart.Location,entry.Value.Location);
                    CompareTable(entry.Value,counterpart,textsA,textsB,pairs,diagnostics,orders,token);
                }
                foreach(var entry in b.OrderBy(t=>t.Key))if(!used.Contains(entry.Key))AddUnmatched(null,entry.Value,pairs);
            }
            return new WordTableMatch{Cells=pairs.ToArray(),OtherA=otherA.ToArray(),OtherB=otherB.ToArray(),
                Diagnostics=diagnostics.ToArray(),Orders=orders.ToArray(),RebasedTables=rebasedTables};
        }

        private static SortedDictionary<int,SortedDictionary<int,Cell>> TableAxis(IEnumerable<Table> tables){
            var axis=new SortedDictionary<int,SortedDictionary<int,Cell>>();
            foreach(var table in tables){
                int index=0;
                var cells=new SortedDictionary<int,Cell>();
                foreach(var row in table.Rows.Values)foreach(var cell in row.Values)cells.Add(++index,cell);
                axis.Add(table.Number,cells);
            }
            return axis;
        }

        private static void KeepMovesAcrossBoundary(string[] storiesA,string[] textsA,string[] rolesA,
            string[] storiesB,string[] textsB,string[] rolesB,HashSet<int> movedA,HashSet<int> movedB,List<WordBlockPair> pairs,CancellationToken token){
            if(!(rolesA.Contains("cell") && rolesB.Contains("paragraph")) && !(rolesA.Contains("paragraph") && rolesB.Contains("cell")))return;
            var left=UniqueTexts(storiesA,textsA,token);
            var right=UniqueTexts(storiesB,textsB,token);
            if(!left.Any(item=>item.Value>=0 && right.ContainsKey(item.Key) && right[item.Key]>=0 && rolesA[item.Value]!=rolesB[right[item.Key]]))return;
            foreach(var pair in WordAlignment.Align(storiesA,textsA,rolesA,storiesB,textsB,rolesB,token)){
                if(pair.A<0 || pair.B<0 || rolesA[pair.A]==rolesB[pair.B] || textsA[pair.A]!=textsB[pair.B] ||
                    String.IsNullOrWhiteSpace(textsA[pair.A]))continue;
                string key=storiesA[pair.A]+"\0"+textsA[pair.A];int a,b;
                if(left.TryGetValue(key,out a) && a==pair.A && right.TryGetValue(key,out b) && b==pair.B){
                    movedA.Add(a);movedB.Add(b);pairs.Add(pair);
                }
            }
        }

        private static Dictionary<string,int> UniqueTexts(string[] stories,string[] texts,CancellationToken token){
            var result=new Dictionary<string,int>(StringComparer.Ordinal);
            for(int index=0;index<texts.Length;index++){
                token.ThrowIfCancellationRequested();
                if(String.IsNullOrWhiteSpace(texts[index]))continue;
                string key=stories[index]+"\0"+texts[index];
                result[key]=result.ContainsKey(key)?-1:index;
            }
            return result;
        }

        private static IEnumerable<Table> ReadTables(string[] locations,string[] texts,string[] geometry,List<int> other,HashSet<int> moved,CancellationToken token){
            var tables=new Dictionary<string,Table>(StringComparer.Ordinal);
            for(int i=0;i<locations.Length;i++){
                token.ThrowIfCancellationRequested();
                if(moved.Contains(i))continue;
                var match=CellPath.Match(locations[i]);
                if(!match.Success){other.Add(i);continue;}
                string name=locations[i].Substring(0,match.Groups[1].Index+match.Groups[1].Length);
                int row=Int32.Parse(match.Groups[2].Value),column=Int32.Parse(match.Groups[3].Value);
                Table table;
                if(!tables.TryGetValue(name,out table))tables.Add(name,table=new Table{Location=name,
                    Region=locations[i].Substring(0,match.Index),Number=Int32.Parse(match.Groups[1].Value)});
                SortedDictionary<int,Cell> cells;
                if(!table.Rows.TryGetValue(row,out cells))table.Rows.Add(row,cells=new SortedDictionary<int,Cell>());
                Cell cell;
                if(!cells.TryGetValue(column,out cell))cells.Add(column,cell=new Cell{Geometry=geometry[i]});
                cell.Blocks.Add(i);
            }
            foreach(var table in tables.Values)foreach(var row in table.Rows.Values)foreach(var cell in row.Values){
                // Include paragraph boundaries. A repeated caption must not anchor multiple rows.
                cell.Text=String.Join("\0",cell.Blocks.Select(i=>texts[i]));
            }
            return tables.Values;
        }

        private static Dictionary<string,List<int>> Index(SortedDictionary<int,SortedDictionary<int,Cell>> axis){
            var posting=new Dictionary<string,List<int>>(StringComparer.Ordinal);
            foreach(var entry in axis)foreach(string text in entry.Value.Values.Select(c=>c.Text).Where(s=>!String.IsNullOrWhiteSpace(s)).Distinct(StringComparer.Ordinal)){
                List<int> indices;
                if(!posting.TryGetValue(text,out indices))posting.Add(text,indices=new List<int>());
                if(indices.Count<=MaxPostings)indices.Add(entry.Key);
            }
            return posting;
        }

        private sealed class Choice {
            public int Index,Score,Second;
            public void Add(int index,int score){
                if(score>Score){Second=Score;Score=score;Index=index;}
                else if(score>Second)Second=score;
            }
        }

        private static Dictionary<int,int> MatchAxis(SortedDictionary<int,SortedDictionary<int,Cell>> a,
            SortedDictionary<int,SortedDictionary<int,Cell>> b,Dictionary<int,int> crossAxis,CancellationToken token,out bool limited){
            var left=Index(a);var right=Index(b);
            var scores=new Dictionary<long,int>();int remaining=AxisBudget;
            // Distinct uncommon labels carry more weight than values repeated down a column.
            foreach(var item in left){
                token.ThrowIfCancellationRequested();
                List<int> matches;
                if(!right.TryGetValue(item.Key,out matches) || item.Value.Count>MaxPostings || matches.Count>MaxPostings)continue;
                remaining-=item.Value.Count*matches.Count;
                if(remaining<0){limited=true;return new Dictionary<int,int>();}
                int weight=Math.Max(1,64/(item.Value.Count*matches.Count));
                foreach(int i in item.Value)foreach(int j in matches){
                    long key=((long)i<<32)|(uint)j;int score;
                    scores.TryGetValue(key,out score);scores[key]=score+weight;
                }
            }
            var bestA=new Dictionary<int,Choice>();var bestB=new Dictionary<int,Choice>();
            foreach(var item in scores){
                token.ThrowIfCancellationRequested();
                int i=(int)(item.Key>>32),j=(int)item.Key,score=item.Value;
                if(crossAxis!=null){
                    remaining-=Math.Max(a[i].Count,b[j].Count);
                    if(remaining<0){limited=true;return new Dictionary<int,int>();}
                    // Evidence in a matched row/column breaks an otherwise equal score.
                    foreach(var coordinate in a[i]){
                        int peer;Cell cell;
                        if(crossAxis.TryGetValue(coordinate.Key,out peer) && b[j].TryGetValue(peer,out cell)){
                            if(!String.IsNullOrWhiteSpace(cell.Text) && cell.Text==coordinate.Value.Text)score+=8;
                            if(!String.IsNullOrWhiteSpace(cell.Geometry) && cell.Geometry==coordinate.Value.Geometry)score++;
                        }
                    }
                }
                Offer(bestA,i,j,score);Offer(bestB,j,i,score);
            }
            var result=new Dictionary<int,int>();
            foreach(var item in bestA){
                var choice=item.Value;var peer=bestB[choice.Index];
                if(peer.Index==item.Key && choice.Score>choice.Second && peer.Score>peer.Second)result.Add(item.Key,choice.Index);
            }
            limited=false;
            return result;
        }

        private static void Offer(Dictionary<int,Choice> choices,int from,int to,int score){
            Choice choice;
            if(!choices.TryGetValue(from,out choice))choices.Add(from,choice=new Choice());
            choice.Add(to,score);
        }

        private static void FillStableAxis(SortedDictionary<int,SortedDictionary<int,Cell>> a,
            SortedDictionary<int,SortedDictionary<int,Cell>> b,Dictionary<int,int> map,bool allowPosition){
            if(!allowPosition)return;
            var anchors=map.OrderBy(pair=>pair.Key).ToArray();
            if(a.Keys.SequenceEqual(b.Keys) && anchors.All(pair=>pair.Key==pair.Value)){
                foreach(int index in a.Keys)if(!map.ContainsKey(index))map.Add(index,index);
                return;
            }
            int[] indicesA=a.Keys.ToArray(),indicesB=b.Keys.ToArray();
            var used=new HashSet<int>(map.Values);
            for(int i=1;i<anchors.Length;i++){
                int afterA=Array.BinarySearch(indicesA,anchors[i-1].Key)+1;
                int afterB=Array.BinarySearch(indicesB,anchors[i-1].Value)+1;
                int nextA=Array.BinarySearch(indicesA,anchors[i].Key);
                int nextB=Array.BinarySearch(indicesB,anchors[i].Value);
                // A sole gap bounded on both sides by the same matched neighbours.
                if(nextA==afterA+1 && nextB==afterB+1 && !map.ContainsKey(indicesA[afterA]) && used.Add(indicesB[afterB]))
                    map.Add(indicesA[afterA],indicesB[afterB]);
            }
        }

        private static void CompareTable(Table a,Table b,string[] textsA,string[] textsB,List<WordBlockPair> pairs,
            List<string> diagnostics,List<WordTableOrder> orders,CancellationToken token){
            var columnsA=a.Columns();var columnsB=b.Columns();
            bool rowLimit,columnLimit,refineLimit;
            var rows=MatchAxis(a.Rows,b.Rows,null,token,out rowLimit);
            var columns=MatchAxis(columnsA,columnsB,rows,token,out columnLimit);
            if(rows.Count<Math.Min(a.Rows.Count,b.Rows.Count) && columns.Count!=0){
                var refined=MatchAxis(a.Rows,b.Rows,columns,token,out refineLimit);
                rowLimit|=refineLimit;
                if(!refineLimit && refined.Count>rows.Count && rows.All(p=>refined.ContainsKey(p.Key) && refined[p.Key]==p.Value))rows=refined;
            }
            // Position is evidence for a stable footprint, including a complete edit in a cell.
            // After a conflicting movement, or a change along the same axis, keep ties separate.
            FillStableAxis(a.Rows,b.Rows,rows,!rowLimit);
            FillStableAxis(columnsA,columnsB,columns,!columnLimit);
            AddOrder(a.Location+" / Ordem de linhas",rows,orders);
            AddOrder(a.Location+" / Ordem de colunas",columns,orders);
            var used=new HashSet<Cell>();var unmatchedA=new List<Cell>();
            foreach(var row in a.Rows){
                token.ThrowIfCancellationRequested();
                int y;SortedDictionary<int,Cell> target;
                if(!rows.TryGetValue(row.Key,out y) || !b.Rows.TryGetValue(y,out target)){
                    unmatchedA.AddRange(row.Value.Values);continue;
                }
                // A row spanning different grid tracks can still have a unique local cell.
                // Reserve those matches before falling back to columns shared across rows.
                var matchedInRow=new Dictionary<Cell,Cell>();
                var targetTexts=UniqueCells(target.Values);
                foreach(var entry in UniqueCells(row.Value.Values)){
                    Cell cell;
                    if(entry.Value!=null && targetTexts.TryGetValue(entry.Key,out cell) && cell!=null){
                        matchedInRow.Add(entry.Value,cell);used.Add(cell);
                    }
                }
                foreach(var entry in row.Value){
                    int x;Cell cell;
                    if(matchedInRow.TryGetValue(entry.Value,out cell) ||
                        columns.TryGetValue(entry.Key,out x) && target.TryGetValue(x,out cell) && used.Add(cell))
                        PairCell(entry.Value,cell,textsA,textsB,pairs,token);
                    else unmatchedA.Add(entry.Value);
                }
            }
            var unmatchedB=b.Rows.Values.SelectMany(row=>row.Values).Where(cell=>!used.Contains(cell)).ToArray();
            var unresolvedTexts=new HashSet<string>(unmatchedA.Select(cell=>cell.Text),StringComparer.Ordinal);
            if(rowLimit || columnLimit || unmatchedB.Any(cell=>unresolvedTexts.Contains(cell.Text)))
                diagnostics.Add(a.Location+": correspondência indeterminada entre células. As diferenças técnicas foram preservadas.");
            foreach(var cell in unmatchedA)AddCell(cell,true,pairs);
            foreach(var cell in unmatchedB)AddCell(cell,false,pairs);
        }

        private static Dictionary<string,Cell> UniqueCells(IEnumerable<Cell> cells){
            var result=new Dictionary<string,Cell>(StringComparer.Ordinal);
            foreach(var cell in cells){
                if(!String.IsNullOrWhiteSpace(cell.Text))result[cell.Text]=result.ContainsKey(cell.Text)?null:cell;
            }
            return result;
        }

        private static void AddOrder(string location,Dictionary<int,int> map,List<WordTableOrder> orders){
            var entries=map.OrderBy(item=>item.Key).ToArray();
            if(!entries.Select(p=>p.Value).SequenceEqual(entries.Select(p=>p.Value).OrderBy(x=>x)))
                orders.Add(new WordTableOrder{Location=location,A=String.Join(" → ",entries.Select(p=>p.Key)),
                    B=String.Join(" → ",entries.Select(p=>p.Value))});
        }

        private static void PairCell(Cell a,Cell b,string[] textsA,string[] textsB,List<WordBlockPair> pairs,CancellationToken token){
            if(a.Blocks.Count==1 && b.Blocks.Count==1){
                pairs.Add(new WordBlockPair{A=a.Blocks[0],B=b.Blocks[0],Change="Substituído"});return;
            }
            string[] textA=a.Blocks.Select(i=>textsA[i]).ToArray(),textB=b.Blocks.Select(i=>textsB[i]).ToArray();
            foreach(var pair in WordAlignment.Align(new string[textA.Length],textA,new string[textA.Length],
                new string[textB.Length],textB,new string[textB.Length],token))
                pairs.Add(new WordBlockPair{A=pair.A<0?-1:a.Blocks[pair.A],B=pair.B<0?-1:b.Blocks[pair.B],Change=pair.Change});
        }

        private static void AddUnmatched(Table a,Table b,List<WordBlockPair> pairs){
            var table=a??b;
            foreach(var row in table.Rows.Values)foreach(var cell in row.Values)AddCell(cell,a!=null,pairs);
        }

        private static void AddCell(Cell cell,bool left,List<WordBlockPair> pairs){
            foreach(int index in cell.Blocks)
                pairs.Add(new WordBlockPair{A=left?index:-1,B=left?-1:index,Change=left?"Removido":"Adicionado"});
        }
    }
}
