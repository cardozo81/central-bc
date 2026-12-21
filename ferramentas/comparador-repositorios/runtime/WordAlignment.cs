using System;
using System.Collections.Generic;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

namespace CentralBC.Comparator {
    public sealed class WordBlockPair {
        public int A {get;internal set;}
        public int B {get;internal set;}
        public string Change {get;internal set;}
    }

    public static class WordAlignment {
        private static readonly Regex Words=new Regex(@"[\p{L}\p{M}\p{Nd}]+",RegexOptions.CultureInvariant);
        private static readonly Regex WordUnits=new Regex(@"[\p{L}\p{M}\p{Nd}]+|\s+|[^\s\p{L}\p{M}\p{Nd}]",RegexOptions.CultureInvariant);

        private sealed class Candidate {
            public int Block,Gap;
            public int Best=-1,Score,Next;
            public void Offer(int index,int score){
                if(score>Score){Next=Score;Score=score;Best=index;}
                else if(score>Next){Next=score;}
            }
        }

        public static bool SameCapture(byte[] a,byte[] b,CancellationToken token){
            token.ThrowIfCancellationRequested();
            if(a==null || b==null || a.Length!=b.Length || a.Length==0 || a.Length>16*1024*1024)return false;
            if(ReferenceEquals(a,b))return true;
            for(int i=0;i<a.Length;i++){
                if((i&65535)==0)token.ThrowIfCancellationRequested();
                if(a[i]!=b[i])return false;
            }
            return true;
        }

        public static WordBlockPair[] Align(string[] storyA,string[] textA,string[] roleA,
            string[] storyB,string[] textB,string[] roleB,CancellationToken token){
            var ids=new Dictionary<string,int>(StringComparer.Ordinal);
            int[] keysA,keysB;
            string a=Encode(storyA,textA,ids,token,out keysA);
            string b=Encode(storyB,textB,ids,token,out keysB);
            var diff=ExactText.Compare(a,b,12001,8000000,token);
            if(diff.Status!="Complete")throw new InvalidOperationException(diff.Diagnostic);

            var left=new List<Candidate>();
            var right=new List<Candidate>();
            var leftIndex=new Dictionary<int,int>();
            var rightIndex=new Dictionary<int,int>();
            int gap=0;
            foreach(var row in diff.Rows){
                token.ThrowIfCancellationRequested();
                if(row.Kind=="Equal"){gap++;continue;}
                if(row.Kind=="Remove"){
                    int index=row.LineA.Value-1;
                    leftIndex.Add(index,left.Count);left.Add(new Candidate{Block=index,Gap=gap});
                }else if(row.Kind=="Add"){
                    int index=row.LineB.Value-1;
                    rightIndex.Add(index,right.Count);right.Add(new Candidate{Block=index,Gap=gap});
                }
            }

            var exact=IndexExact(right,keysB);
            var leftCounts=IndexExact(left,keysA);
            var wordIndex=new Dictionary<string,List<int>>(StringComparer.Ordinal);
            var rightWords=new List<HashSet<string>>();
            for(int i=0;i<right.Count;i++){
                token.ThrowIfCancellationRequested();
                var words=GetWords(textB[right[i].Block]);
                rightWords.Add(words);
                foreach(string word in words){
                    List<int> hits;
                    if(!wordIndex.TryGetValue(word,out hits)){hits=new List<int>();wordIndex.Add(word,hits);}
                    if(hits.Count<=12)hits.Add(i);
                }
            }

            for(int i=0;i<left.Count;i++){
                token.ThrowIfCancellationRequested();
                int l=left[i].Block;
                List<int> hits;
                if(exact.TryGetValue(keysA[l],out hits) && hits.Count<=24){
                    foreach(int j in hits){
                        int r=right[j].Block;
                        int context=NeighborScore(keysA,l,keysB,r);
                        if(hits.Count==1 && leftCounts[keysA[l]].Count==1 || context>0)
                            Offer(left,right,i,j,1000+context);
                    }
                }
                var words=GetWords(textA[l]);
                if(words.Count<3)continue;
                var candidates=new HashSet<int>();
                foreach(string word in words){
                    if(wordIndex.TryGetValue(word,out hits) && hits.Count<=12)
                        foreach(int j in hits)candidates.Add(j);
                }
                if(candidates.Count>96)continue;
                foreach(int j in candidates){
                    int r=right[j].Block;
                    if(keysA[l]==keysB[r] || storyA[l]!=storyB[r] || roleA[l]!=roleB[r])continue;
                    int common=0;
                    foreach(string word in words)if(rightWords[j].Contains(word))common++;
                    int score=200*common/(words.Count+rightWords[j].Count);
                    bool sameGap=left[i].Gap==right[j].Gap;
                    if(common>=3 && score>=(sameGap?64:75))
                        Offer(left,right,i,j,score+(sameGap?30:0)+NeighborScore(keysA,l,keysB,r)/4);
                }
            }

            var pairA=new Dictionary<int,int>();
            var pairedB=new HashSet<int>();
            for(int i=0;i<left.Count;i++){
                var item=left[i];
                if(item.Best<0)continue;
                var other=right[item.Best];
                // Require both sides to prefer the same candidate with a clear margin.
                if(other.Best!=i || item.Score-item.Next<8 || other.Score-other.Next<8)continue;
                pairA.Add(i,item.Best);pairedB.Add(item.Best);
            }
            // A single unmatched block between the same anchors can be a complete rewrite.
            var remainingA=SingleByGap(left,storyA,roleA,i=>pairA.ContainsKey(i));
            var remainingB=SingleByGap(right,storyB,roleB,i=>pairedB.Contains(i));
            foreach(var item in remainingA){
                int i=item.Value,j;
                if(i<0 || !remainingB.TryGetValue(item.Key,out j) || j<0)continue;
                int l=left[i].Block,r=right[j].Block;
                if(storyA[l]!=storyB[r] || roleA[l]!=roleB[r])continue;
                if(left[i].Best>=0 || right[j].Best>=0)continue;
                pairA.Add(i,j);pairedB.Add(j);
            }
            var reordered=FindReordered(left,right,pairA);
            var output=new List<WordBlockPair>();
            foreach(var row in diff.Rows){
                token.ThrowIfCancellationRequested();
                int l=row.LineA.GetValueOrDefault()-1,r=row.LineB.GetValueOrDefault()-1;
                if(row.Kind=="Equal")output.Add(new WordBlockPair{A=l,B=r,Change="Alterado"});
                else if(row.Kind=="Remove"){
                    int j,i=leftIndex[l];
                    if(pairA.TryGetValue(i,out j)){
                        bool moved=left[i].Gap!=right[j].Gap || reordered.Contains(i);
                        output.Add(new WordBlockPair{A=l,B=right[j].Block,Change=moved?"Deslocado":"Substituído"});
                    }else output.Add(new WordBlockPair{A=l,B=-1,Change="Removido"});
                }else if(row.Kind=="Add" && !pairedB.Contains(rightIndex[r]))
                    output.Add(new WordBlockPair{A=-1,B=r,Change="Adicionado"});
            }
            return output.ToArray();
        }

        private static HashSet<int> FindReordered(List<Candidate> left,List<Candidate> right,Dictionary<int,int> pairs){
            var result=new HashSet<int>();
            var limits=new Dictionary<int,int>();
            // Only matched blocks in the same exact-anchor interval can form a local reordering.
            for(int i=0;i<left.Count;i++){
                int j,limit,gap=left[i].Gap;
                if(!pairs.TryGetValue(i,out j) || right[j].Gap!=gap)continue;
                if(limits.TryGetValue(gap,out limit) && limit>j)result.Add(i);
                else limits[gap]=j;
            }
            limits.Clear();
            for(int i=left.Count-1;i>=0;i--){
                int j,limit,gap=left[i].Gap;
                if(!pairs.TryGetValue(i,out j) || right[j].Gap!=gap)continue;
                if(limits.TryGetValue(gap,out limit) && limit<j)result.Add(i);
                else limits[gap]=j;
            }
            return result;
        }

        private static Dictionary<string,int> SingleByGap(List<Candidate> items,string[] stories,string[] roles,Func<int,bool> matched){
            var gaps=new Dictionary<string,int>(StringComparer.Ordinal);
            for(int i=0;i<items.Count;i++){
                if(matched(i))continue;
                int block=items[i].Block;
                string gap=items[i].Gap+"\0"+stories[block]+"\0"+roles[block];
                gaps[gap]=gaps.ContainsKey(gap)?-1:i;
            }
            return gaps;
        }

        private static void Offer(List<Candidate> left,List<Candidate> right,int a,int b,int score){
            left[a].Offer(b,score);right[b].Offer(a,score);
        }

        private static int NeighborScore(int[] a,int l,int[] b,int r){
            int score=0;
            if(l>0 && r>0 && a[l-1]==b[r-1] && a[l-1]!=a[l])score+=16;
            if(l+1<a.Length && r+1<b.Length && a[l+1]==b[r+1] && a[l+1]!=a[l])score+=16;
            return score;
        }

        private static Dictionary<int,List<int>> IndexExact(List<Candidate> items,int[] keys){
            var index=new Dictionary<int,List<int>>();
            for(int i=0;i<items.Count;i++){
                int key=keys[items[i].Block];
                List<int> hits;
                if(!index.TryGetValue(key,out hits)){hits=new List<int>();index.Add(key,hits);}
                hits.Add(i);
            }
            return index;
        }

        private static HashSet<string> GetWords(string text){
            var words=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            int span=Math.Min(text.Length,2048),count=0;
            for(var match=Words.Match(text,0,span);match.Success && count++<64;match=match.NextMatch())
                words.Add(match.Value);
            return words;
        }

        private static string Encode(string[] stories,string[] texts,Dictionary<string,int> ids,
            CancellationToken token,out int[] keys){
            var encoded=new StringBuilder();
            keys=new int[texts.Length];
            for(int i=0;i<texts.Length;i++){
                token.ThrowIfCancellationRequested();
                string key=stories[i]+"\0"+texts[i];
                int id;
                if(!ids.TryGetValue(key,out id)){id=ids.Count+1;ids.Add(key,id);}
                keys[i]=id;
                encoded.Append(id).Append('\n');
            }
            return encoded.ToString();
        }

        public static TextSpan[] WordSpans(string a,string b,bool sideA){
            var diff=ExactText.Compare(a,b,2,64000);
            string text=sideA?a:b,kind=sideA?"Remove":"Add";
            foreach(var row in diff.Rows){
                if(row.Kind!=kind || row.ChangedSpans==null || row.ChangedSpans.Length==0)continue;
                var result=new List<TextSpan>();
                int change=0;
                foreach(Match unit in WordUnits.Matches(text)){
                    while(change<row.ChangedSpans.Length && row.ChangedSpans[change].Start+row.ChangedSpans[change].Length<=unit.Index)change++;
                    if(change==row.ChangedSpans.Length)break;
                    if(row.ChangedSpans[change].Start>=unit.Index+unit.Length)continue;
                    var last=result.Count==0?null:result[result.Count-1];
                    if(last!=null && last.Start+last.Length==unit.Index)last.Length+=unit.Length;
                    else result.Add(new TextSpan{Start=unit.Index,Length=unit.Length});
                }
                return result.ToArray();
            }
            return new TextSpan[0];
        }
    }
}
