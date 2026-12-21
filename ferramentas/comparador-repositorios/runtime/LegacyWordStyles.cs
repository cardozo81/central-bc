using System;
using System.Collections.Generic;
using System.Threading;

namespace CentralBC.Comparator {
    public static partial class LegacyWord {
        private sealed class WordStyle {
            public int Parent,Kind,BuiltIn;
            public SortedDictionary<string,string> Paragraph,Character,Row;
            public bool TableConditions;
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
                foreach(string key in FontProperties){
                    string code;
                    if(!properties.TryGetValue(key,out code))continue;
                    int index;
                    if(Int32.TryParse(code,out index) && index>=0 && index<fonts.Length && fonts[index].Length!=0)properties[key]=fonts[index];
                    else{properties.Remove(key);Incomplete=true;}
                }
                return FormatWordProperties(properties);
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
                var result=new WordStyle{Paragraph=NewWordPropertyMap(),Character=NewWordPropertyMap(),Row=NewWordPropertyMap()};
                for(int i=chain.Count-1;i>=0;i--){
                    ApplyWordProperties(result.Paragraph,chain[i].Paragraph);
                    ApplyWordProperties(result.Character,chain[i].Character);
                    ApplyWordProperties(result.Row,chain[i].Row);
                    result.TableConditions|=chain[i].TableConditions;
                }
                int builtIn=definitions[index].BuiltIn;
                if(kind==1 && builtIn>=1 && builtIn<=9)result.Paragraph["Nivel do titulo"]=builtIn.ToString();
                cache[index]=result;
                return result;
            }

            public string ParagraphFormat(FormatSpan paragraph){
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
                return FormatWordProperties(effective);
            }

            public string TableRowFormat(FormatSpan row){
                WordStyle style=null;
                // Zero/no style is also used for the default table style.
                if(row.TableStyle>0 && row.TableStyle<4095){
                    style=Resolve(row.TableStyle,3);
                    if(style==null)TableStylesIncomplete=true;
                }
                if(row.TableConditions || style!=null && style.TableConditions)TableStylesIncomplete=true;
                if(style==null && row.RowProperties==null)return "";
                var effective=NewWordPropertyMap();
                ApplyWordProperties(effective,style==null?null:style.Row);
                ApplyWordProperties(effective,row.RowProperties);
                return FormatWordProperties(effective);
            }

            public string CharacterFormat(FormatSpan paragraph,FormatSpan run){
                var paragraphStyle=Resolve(paragraph==null||paragraph.Style<0?0:paragraph.Style,1);
                var runStyle=Resolve(run==null?-1:run.Style,2);
                if(paragraphStyle==null && runStyle==null && (run==null||run.Properties.Count==0))return "";
                var effective=NewWordPropertyMap();
                ApplyWordProperties(effective,paragraphStyle==null?null:paragraphStyle.Character);
                ApplyWordProperties(effective,runStyle==null?null:runStyle.Character);
                ApplyWordProperties(effective,run==null?null:run.Properties);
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
                                var table=DecodeFormatting(source,pos,pos+size);
                                style.Row=table.RowProperties;
                                style.TableConditions=table.TableConditions;
                            }catch(System.IO.InvalidDataException){style.TableConditions=true;}
                        }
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
