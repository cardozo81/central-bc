using System;
using System.Collections.Generic;
using System.Threading;

namespace CentralBC.Comparator {
    public static partial class LegacyWord {
        private sealed class WordStyle {
            public int Parent,Kind,BuiltIn;
            public SortedDictionary<string,string> Paragraph,Character;
            public FormatSpan Table;
        }

        private static void ReadTableCondition(FormatSpan target,byte[] data,int start,int end){
            if(end-start<3){target.TableStyleIncomplete=true;return;}
            int condition=U16(data,start+1);
            // MS-DOC 2.9.41 defines one of twelve single-bit selectors.
            if(condition==0 || condition>0x0800 || (condition&(condition-1))!=0){target.TableStyleIncomplete=true;return;}
            try{
                var patch=DecodeFormatting(data,start+3,end,true);
                if(target.TableConditions==null)target.TableConditions=new Dictionary<int,FormatSpan>();
                FormatSpan old;
                if(target.TableConditions.TryGetValue(condition,out old)){
                    var combined=new FormatSpan();
                    ApplyTableLayer(combined,old);
                    ApplyTableLayer(combined,patch);
                    patch=combined;
                }
                target.TableConditions[condition]=patch;
            }catch(System.IO.InvalidDataException){target.TableStyleIncomplete=true;}
        }

        private static void ApplyTableLayer(FormatSpan target,FormatSpan source){
            if(source==null)return;
            if(source.RowProperties!=null){
                if(target.RowProperties==null)target.RowProperties=NewWordPropertyMap();
                ApplyWordProperties(target.RowProperties,source.RowProperties);
            }
            if(source.Properties!=null && source.Properties.Count>0){
                if(target.Properties==null)target.Properties=NewWordPropertyMap();
                ApplyWordProperties(target.Properties,source.Properties);
            }
            if(source.ConditionalCharacters!=null && source.ConditionalCharacters.Count>0){
                if(target.ConditionalCharacters==null)target.ConditionalCharacters=NewWordPropertyMap();
                ApplyWordProperties(target.ConditionalCharacters,source.ConditionalCharacters);
            }
            if(source.HasTableShading){target.HasTableShading=true;target.TableShading=source.TableShading;}
            if(source.TableLook>=0)target.TableLook=source.TableLook;
            if(source.RowBand!=0)target.RowBand=source.RowBand;
            if(source.ColumnBand!=0)target.ColumnBand=source.ColumnBand;
            target.TableStyleIncomplete|=source.TableStyleIncomplete;
        }

        private static IEnumerable<int> ActiveTableConditions(int look,int row,bool last,int column,int width,int rows,int columns){
            bool firstRow=row==0 && (look&0x20)!=0,lastRow=last && (look&0x40)!=0;
            bool firstColumn=column==0 && (look&0x80)!=0,lastColumn=column==width-1 && (look&0x100)!=0;
            if((look&0x400)==0 && !firstColumn && !lastColumn)
                yield return (Math.Max(0,column-((look&0x80)!=0?1:0))/Math.Max(1,columns))%2==0?0x10:0x20;
            if((look&0x200)==0 && !firstRow && !lastRow)
                yield return (Math.Max(0,row-((look&0x20)!=0?1:0))/Math.Max(1,rows))%2==0?0x40:0x80;
            if(firstColumn)yield return 4;
            if(lastColumn)yield return 8;
            if(firstRow)yield return 1;
            if(lastRow)yield return 2;
            if(firstRow && firstColumn)yield return 0x200;
            if(firstRow && lastColumn)yield return 0x100;
            if(lastRow && firstColumn)yield return 0x800;
            if(lastRow && lastColumn)yield return 0x400;
        }

        private sealed class LegacyStyles {
            private readonly WordStyle[] definitions;
            private readonly WordStyle[] cache;
            private string[] fonts=new string[0];
            private static readonly string[] FontProperties={"Fonte latina","Fonte leste-asiática","Fonte complementar","Fonte de escrita complexa"};
            public bool Incomplete {get;private set;}
            public LegacyList[] Lists=new LegacyList[0];
            public bool ListsIncomplete {get;private set;}
            public bool TableStylesIncomplete {get;private set;}

            public LegacyStyles(WordStyle[] definitions=null){
                this.definitions=definitions??new WordStyle[0];
                cache=new WordStyle[this.definitions.Length];
            }

            public void ReadFonts(byte[] data){
                if(data.Length==0)return;
                int count=U16(data,0),extra=U16(data,2),offset=4;
                Require(count<=4096 && extra==0,"Invalid DOC font table.");
                var names=new string[count];
                for(int i=0;i<count;i++){
                    Require(offset<data.Length,"Truncated DOC font table.");
                    int length=data[offset]+1;
                    Require(length>=42 && length<=data.Length-offset,"Invalid DOC font definition.");
                    int name=offset+40,end=offset+length,stop=name;
                    while(stop<=end-2 && U16(data,stop)!=0)stop+=2;
                    Require(stop<=end-2,"Unterminated DOC font name.");
                    names[i]=System.Text.Encoding.Unicode.GetString(data,name,stop-name);
                    offset=end;
                }
                fonts=names;
            }

            private string WithFontNames(SortedDictionary<string,string> properties){
                SortedDictionary<string,string> display=null;
                foreach(string key in FontProperties){
                    string code;
                    if(!properties.TryGetValue(key,out code))continue;
                    if(display==null)display=new SortedDictionary<string,string>(properties,StringComparer.Ordinal);
                    int index;
                    if(Int32.TryParse(code,out index) && index>=0 && index<fonts.Length && fonts[index].Length!=0)display[key]=fonts[index];
                    else{display.Remove(key);Incomplete=true;}
                }
                return FormatWordProperties(display??properties);
            }

            private WordStyle Resolve(int index,int kind){
                if(definitions.Length==0 || index<0 || index==4095)return null;
                if(index>=definitions.Length || definitions[index]==null || definitions[index].Kind!=kind){
                    Incomplete=true;
                    return null;
                }
                if(cache[index]!=null)return cache[index];
                var chain=new List<WordStyle>();
                var seen=new HashSet<int>();
                int current=index;
                while(current!=4095){
                    if(current>=definitions.Length || definitions[current]==null || definitions[current].Kind!=kind ||
                        !seen.Add(current) || chain.Count>=32){
                        Incomplete=true;
                        break;
                    }
                    chain.Add(definitions[current]);
                    current=definitions[current].Parent;
                }
                var result=new WordStyle{Paragraph=NewWordPropertyMap(),Character=NewWordPropertyMap(),Table=kind==3?new FormatSpan():null};
                for(int i=chain.Count-1;i>=0;i--){
                    ApplyWordProperties(result.Paragraph,chain[i].Paragraph);
                    ApplyWordProperties(result.Character,chain[i].Character);
                    if(kind==3){
                        var table=result.Table;
                        var layer=chain[i].Table;
                        ApplyTableLayer(table,layer);
                        if(layer==null || layer.TableConditions==null)continue;
                        if(table.TableConditions==null)table.TableConditions=new Dictionary<int,FormatSpan>();
                        foreach(var region in layer.TableConditions){
                            FormatSpan patch;
                            if(!table.TableConditions.TryGetValue(region.Key,out patch))table.TableConditions.Add(region.Key,patch=new FormatSpan());
                            ApplyTableLayer(patch,region.Value);
                        }
                    }
                }
                int builtIn=definitions[index].BuiltIn;
                if(kind==1 && builtIn>=1 && builtIn<=9)result.Paragraph["Nivel do titulo"]=builtIn.ToString();
                cache[index]=result;
                return result;
            }

            public string ParagraphFormat(FormatSpan paragraph,out SortedDictionary<string,string> properties){
                properties=paragraph==null?null:paragraph.Properties;
                var style=Resolve(paragraph==null||paragraph.Style<0?0:paragraph.Style,1);
                if((style==null || style.Paragraph.Count==0) &&
                    (paragraph==null || !paragraph.Properties.ContainsKey(ListInstanceKey) && !paragraph.Properties.ContainsKey(ListLevelKey)))
                    return paragraph==null?"":paragraph.Format;
                var effective=NewWordPropertyMap();
                ApplyWordProperties(effective,style==null?null:style.Paragraph);
                ApplyWordProperties(effective,paragraph==null?null:paragraph.Properties);
                string instanceValue,levelValue;
                int instance=0,level=0;
                if(effective.TryGetValue(ListInstanceKey,out instanceValue))Int32.TryParse(instanceValue,out instance);
                if(effective.TryGetValue(ListLevelKey,out levelValue))Int32.TryParse(levelValue,out level);
                if(instance!=0){
                    if(instance>0 && instance<Lists.Length && level>=0 && level<9 && Lists[instance].Levels[level]!=null){
                        var list=Lists[instance];
                        var definition=list.Levels[level];
                        ApplyWordProperties(effective,definition.Paragraph);
                        ApplyWordProperties(effective,paragraph==null?null:paragraph.Properties);
                        effective["Lista"]=list.Advance(level);
                        if(definition.Marker.Count>0)effective["Formatação do marcador"]=FormatWordProperties(definition.Marker);
                    }else ListsIncomplete=true;
                }
                effective.Remove(ListInstanceKey);effective.Remove(ListLevelKey);
                properties=effective;
                return FormatWordProperties(effective);
            }

            public void ApplyTableCell(LegacyWordParagraph paragraph,FormatSpan row,int rowIndex,bool last,int column,int width){
                WordStyle style=null;
                // Zero/no style is also used for the default table style.
                if(row.TableStyle>0 && row.TableStyle<4095){
                    style=Resolve(row.TableStyle,3);
                    if(style==null)TableStylesIncomplete=true;
                }
                var table=style==null?null:style.Table;
                var effective=new FormatSpan();
                if(table!=null){
                    ApplyTableLayer(effective,table);
                    if(style.Paragraph.Count!=0){
                        if(effective.Properties==null)effective.Properties=NewWordPropertyMap();
                        ApplyWordProperties(effective.Properties,style.Paragraph);
                    }
                    if(style.Character.Count!=0){
                        if(effective.ConditionalCharacters==null)effective.ConditionalCharacters=NewWordPropertyMap();
                        ApplyWordProperties(effective.ConditionalCharacters,style.Character);
                    }
                }
                var inherited=table==null?null:table.TableConditions;
                int look=row.TableLook>=0?row.TableLook:effective.TableLook;
                if(inherited!=null || row.TableConditions!=null){
                    if(look<0)TableStylesIncomplete=true;
                    else foreach(int selector in ActiveTableConditions(look,rowIndex,last,column,width,
                        row.RowBand>0?row.RowBand:effective.RowBand,row.ColumnBand>0?row.ColumnBand:effective.ColumnBand)){
                        FormatSpan inheritedPatch,directPatch;
                        string previousShade=effective.TableShading;
                        if(inherited!=null && inherited.TryGetValue(selector,out inheritedPatch))ApplyTableLayer(effective,inheritedPatch);
                        if(row.TableConditions!=null && row.TableConditions.TryGetValue(selector,out directPatch))ApplyTableLayer(effective,directPatch);
                        if(effective.TableShading==null)effective.TableShading=previousShade;
                    }
                }
                if(effective.TableStyleIncomplete || row.TableStyleIncomplete)TableStylesIncomplete=true;
                if(effective.Properties!=null){
                    ApplyWordProperties(effective.Properties,paragraph.ParagraphProperties);
                    paragraph.Format=FormatWordProperties(effective.Properties);
                }
                if(effective.ConditionalCharacters!=null)foreach(var run in paragraph.Runs){
                    var visual=new SortedDictionary<string,string>(effective.ConditionalCharacters,StringComparer.Ordinal);
                    ApplyWordProperties(visual,run.CharacterProperties);
                    run.Format=WithFontNames(visual);
                }
                SortedDictionary<string,string> directCell=null;
                if(row.CellProperties!=null)row.CellProperties.TryGetValue(column,out directCell);
                if(effective.RowProperties==null && (row.RowProperties!=null || directCell!=null))effective.RowProperties=NewWordPropertyMap();
                ApplyWordProperties(effective.RowProperties,row.RowProperties);
                ApplyWordProperties(effective.RowProperties,directCell);
                if(effective.RowProperties!=null)AppendCellFormat(paragraph,FormatWordProperties(effective.RowProperties));
                if(row.CellGeometry!=null && column<row.CellGeometry.Length){
                    paragraph.TableGeometry=row.CellGeometry[column];
                    AppendCellFormat(paragraph,paragraph.TableGeometry);
                }
                string shading=row.CellShading!=null && column<row.CellShading.Length?row.CellShading[column]:null;
                AppendCellFormat(paragraph,shading??row.TableShading??effective.TableShading);
            }

            private static void AppendCellFormat(LegacyWordParagraph paragraph,string format){
                if(!String.IsNullOrEmpty(format))paragraph.Format=paragraph.Format.Length==0?format:paragraph.Format+"\n"+format;
            }

            public string CharacterFormat(FormatSpan paragraph,FormatSpan run,out SortedDictionary<string,string> properties){
                properties=null;
                var paragraphStyle=Resolve(paragraph==null||paragraph.Style<0?0:paragraph.Style,1);
                var runStyle=Resolve(run==null?-1:run.Style,2);
                if(paragraphStyle==null && runStyle==null && (run==null||run.Properties.Count==0))return "";
                var effective=NewWordPropertyMap();
                ApplyWordProperties(effective,paragraphStyle==null?null:paragraphStyle.Character);
                ApplyWordProperties(effective,runStyle==null?null:runStyle.Character);
                ApplyWordProperties(effective,run==null?null:run.Properties);
                properties=effective;
                return WithFontNames(effective);
            }
        }

        private static LegacyStyles ReadStyleSheet(byte[] source,CancellationToken token){
            if(source.Length==0)return new LegacyStyles();
            int header=U16(source,0),count=U16(source,2),fixedSize=U16(source,4);
            Require(header>=6 && header<=source.Length-2 && count<=4095 && fixedSize>=10,"Invalid DOC style sheet.");
            int offset=header+2;
            var styles=new WordStyle[count];
            for(int i=0;i<count;i++){
                token.ThrowIfCancellationRequested();
                int bytes=U16(source,offset);offset+=2;
                if(bytes==0)continue;
                Require(bytes>=fixedSize+4 && bytes<=source.Length-offset,"Truncated DOC style definition.");
                int end=offset+bytes;
                int kindAndParent=U16(source,offset+2),blocks=U16(source,offset+4)&15;
                int kind=kindAndParent&15;
                if(kind==1 || kind==2 || kind==3){
                    var style=new WordStyle{Kind=kind,Parent=kindAndParent>>4,BuiltIn=U16(source,offset)&4095};
                    int name=offset+fixedSize,characters=U16(source,name);
                    int pos=name+2+2*(characters+1);
                    Require(pos<=end,"Truncated DOC style name.");
                    for(int j=0;j<blocks;j++){
                        Require(pos<=end-2,"Truncated DOC style properties.");
                        int size=U16(source,pos);pos+=2;
                        Require(size<=end-pos,"Invalid DOC style properties.");
                        if(kind==3 && j==0){
                            try{
                                style.Table=DecodeFormatting(source,pos,pos+size);
                            }catch(System.IO.InvalidDataException){style.Table=new FormatSpan{TableStyleIncomplete=true};}
                        }
                        else if(kind==3 && j==1 && size>=2)style.Paragraph=DecodeFormatting(source,pos+2,pos+size).Properties;
                        else if(kind==3 && j==2)style.Character=DecodeFormatting(source,pos,pos+size).Properties;
                        else if(kind==1 && j==0 && size>=2)style.Paragraph=DecodeFormatting(source,pos+2,pos+size).Properties;
                        else if((kind==1 && j==1) || (kind==2 && j==0))style.Character=DecodeFormatting(source,pos,pos+size).Properties;
                        pos+=size+(size&1);
                    }
                    styles[i]=style;
                }
                offset=end;
            }
            return new LegacyStyles(styles);
        }

        private static SortedDictionary<string,string> NewWordPropertyMap(){
            return new SortedDictionary<string,string>(StringComparer.Ordinal);
        }

        private static void SetWordToggle(SortedDictionary<string,string> values,string property,byte value){
            if(value==0 || value==1)values[property]=value==1?"sim":"nao";
            else if(value==129)values[property]="alternar";
        }

        private static void ApplyWordProperties(SortedDictionary<string,string> target,SortedDictionary<string,string> values){
            if(values==null)return;
            foreach(var item in values){
                if(item.Value!="alternar"){target[item.Key]=item.Value;continue;}
                string previous;
                target[item.Key]=target.TryGetValue(item.Key,out previous)&&previous=="sim"?"nao":"sim";
            }
        }

        private static string FormatWordProperties(SortedDictionary<string,string> values){
            var formatted=new List<string>();
            foreach(var value in values)formatted.Add(value.Key+": "+value.Value);
            return String.Join("\n",formatted.ToArray());
        }
    }
}
