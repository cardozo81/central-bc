// Bounded text projection for the Word 97–2007 binary document piece table.
using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Text;
using System.Threading;

namespace CentralBC.Comparator {
    public sealed class LegacyWordStory {
        public string Label {get;internal set;}
        public string Text {get;internal set;}
        public bool Administrative {get;internal set;}
        public int? ReferenceCharacter {get;internal set;}
        public string Anchor {get;internal set;}
        public LegacyWordParagraph[] Paragraphs {get;internal set;}
    }
    public sealed class LegacyWordParagraph {
        public string Text {get;internal set;}
        public string Format {get;internal set;}
        public LegacyWordRun[] Runs {get;internal set;}
        public string Objects {get;internal set;}
        public string Preview {get;internal set;}
        public string TableLocation {get;internal set;}
        public string TableGeometry {get;internal set;}
        public string TextBoxLocation {get;internal set;}
        internal int SourceStart {get;set;}
        internal SortedDictionary<string,string> ParagraphProperties {get;set;}
    }
    public sealed class LegacyWordRun {
        public int Start {get;internal set;}
        public int Length {get;internal set;}
        public string Format {get;internal set;}
        internal SortedDictionary<string,string> CharacterProperties {get;set;}
    }
    public sealed class LegacyWordObservation {
        public LegacyWordStory[] Stories {get;internal set;}
        public Dictionary<string,string> Sections {get;internal set;}
        public Dictionary<string,string> ShapePreviews {get;internal set;}
        public Dictionary<string,string> Metadata {get;internal set;}
        public string[] Diagnostics {get;internal set;}
    }
    public static partial class LegacyWord {
        private const string CompressedMap="\u20ac\u0081\u201a\u0192\u201e\u2026\u2020\u2021\u02c6\u2030\u0160\u2039\u0152\u008d\u017d\u008f\u0090\u2018\u2019\u201c\u201d\u2022\u2013\u2014\u02dc\u2122\u0161\u203a\u0153\u009d\u017e\u0178";
        private static void Require(bool valid,string reason) {
            if(!valid)throw new InvalidDataException(reason);
        }
        private sealed class Piece {
            public int Cp,Count,Fc,Width;
        }
        private sealed class FormatSpan {
            public int Start,End;
            public string Format;
            public SortedDictionary<string,string> Properties;
            public int Style=-1;
            public bool Deleted,Inserted,NonPictureObject;
            public int PictureOffset=-1;
            public int TableDepth;
            public bool InTable,RowEnd,InnerCellEnd,InnerRowEnd;
            public string[] CellGeometry,CellShading;
            public Dictionary<int,SortedDictionary<string,string>> CellProperties;
            public SortedDictionary<string,string> RowProperties;
            public int TableStyle=-1;
            public int TableLook=-1,RowBand,ColumnBand;
            public string TableShading;
            public Dictionary<int,FormatSpan> TableConditions;
            public SortedDictionary<string,string> ConditionalCharacters;
            public bool TableStyleIncomplete,HasTableShading;
        }
        private sealed class TablePosition {
            public readonly int Number;
            public int Row=1,Column=1;
            private List<LegacyWordParagraph> paragraphs=new List<LegacyWordParagraph>();
            private List<int> columns=new List<int>();
            private List<LegacyWordParagraph> pendingParagraphs;
            private List<int> pendingColumns;
            private FormatSpan pendingRow;
            private int pendingWidth;
            public TablePosition(int number){Number=number;}
            public void Add(LegacyWordParagraph paragraph,bool cellEnd){
                paragraph.TableLocation=String.Format(System.Globalization.CultureInfo.InvariantCulture,
                    "Tabela {0} / Linha {1} / Coluna {2}",Number,Row,Column);
                paragraphs.Add(paragraph);columns.Add(Column-1);
                if(cellEnd)Column++;
            }
            public void NextRow(FormatSpan row,LegacyStyles styles){
                Flush(styles,false);
                pendingRow=row;pendingParagraphs=paragraphs;pendingColumns=columns;
                pendingWidth=row.CellGeometry==null?Math.Max(Column-1,columns.Count==0?0:columns[columns.Count-1]+1):row.CellGeometry.Length;
                paragraphs=new List<LegacyWordParagraph>();columns=new List<int>();
                Row++;Column=1;
            }
            public void Flush(LegacyStyles styles,bool last){
                if(pendingRow==null)return;
                for(int i=0;i<pendingParagraphs.Count;i++)
                    styles.ApplyTableCell(pendingParagraphs[i],pendingRow,Row-2,last,pendingColumns[i],pendingWidth);
                pendingRow=null;pendingParagraphs=null;pendingColumns=null;
            }
        }
        private sealed class DocumentPicture {
            public string Evidence,Preview;
        }
        private sealed class DocumentPictures {
            private readonly byte[] data;
            private readonly CancellationToken token;
            private readonly Dictionary<int,DocumentPicture> cache=new Dictionary<int,DocumentPicture>();
            private int occurrences,contentBudget=16*1024*1024,previewBudget=1024*1024;
            public bool Incomplete {get;private set;}
            public DocumentPictures(byte[] data,CancellationToken token){this.data=data;this.token=token;}
            public DocumentPicture Find(int offset){
                if(++occurrences>12000){Incomplete=true;return null;}
                DocumentPicture picture;
                if(cache.TryGetValue(offset,out picture))return picture;
                try{picture=Read(offset);}
                catch(InvalidDataException){picture=null;}
                if(picture==null)Incomplete=true;
                cache.Add(offset,picture);
                return picture;
            }
            private DocumentPicture Read(int start){
                const int descriptorSize=68;
                token.ThrowIfCancellationRequested();
                Require(data!=null && start>=0 && start<=data.Length-descriptorSize,"DOC picture storage unavailable.");
                int length=I32(data,start),header=U16(data,start+4),mode=U16(data,start+6);
                Require(header>=descriptorSize && length>header && length<=data.Length-start,"Invalid DOC picture descriptor.");
                // External picture names and OLE data are deliberately not resolved.
                if(mode!=0x64)return null;
                int end=start+length,shape=start+header;
                int record=OfficeArtEnd(data,shape,end);
                Require(U16(data,shape+2)==0xf004,"DOC inline picture shape is missing.");
                if(record==end)return null;
                var picture=ReadImage(data,record,end,null);
                if(picture!=null)picture.Evidence+=String.Format(System.Globalization.CultureInfo.InvariantCulture,
                    "; largura: {0}; altura: {1} twips; escala: {2} / {3} milésimos",
                    U16(data,start+28),U16(data,start+30),U16(data,start+32),U16(data,start+34));
                return picture;
            }
            public DocumentPicture ReadImage(byte[] source,int record,int limit,byte[] delayStream){
                int recordEnd=OfficeArtEnd(source,record,limit);
                if(U16(source,record+2)==0xf007){
                    const int storeHeader=36;
                    int store=record+8;
                    Require(recordEnd-store>=storeHeader,"Truncated DOC picture store entry.");
                    record=store+storeHeader+source[store+33];
                    Require(record<=recordEnd,"Invalid DOC picture store name.");
                    if(record==recordEnd){
                        int delayed=I32(source,store+28);
                        if(delayStream==null || delayed<=0)return null;
                        source=delayStream;record=delayed;recordEnd=delayStream.Length;
                    }
                    recordEnd=OfficeArtEnd(source,record,recordEnd);
                }
                int type=U16(source,record+2);
                if(type==0xf01a || type==0xf01b)return ReadMetafile(source,record,recordEnd,type);
                if(type!=0xf01e && type!=0xf01d && type!=0xf02a && type!=0xf01f && type!=0xf029)return null;
                string format=type==0xf01e?"PNG":type==0xf01f?"DIB":type==0xf029?"TIFF":"JPEG";
                for(int tags=17;tags<=33;tags+=16){
                    int content=record+8+tags,contentLength=recordEnd-content;
                    if(contentLength<8 || contentLength>contentBudget)continue;
                    bool signature=type==0xf01e?
                        source[content]==137&&source[content+1]==80&&source[content+2]==78&&source[content+3]==71&&
                        source[content+4]==13&&source[content+5]==10&&source[content+6]==26&&source[content+7]==10:
                        type==0xf01f?(I32(source,content)==12 || I32(source,content)==40 || I32(source,content)==108 || I32(source,content)==124):
                        type==0xf029?(I32(source,content)==0x002a4949 || I32(source,content)==0x2a004d4d):
                        source[content]==255&&source[content+1]==216&&source[content+2]==255;
                    if(!signature)continue;
                    var bytes=new byte[contentLength];
                    Buffer.BlockCopy(source,content,bytes,0,contentLength);
                    contentBudget-=contentLength;
                    var picture=new DocumentPicture{Evidence="Imagem "+format+" SHA-256: "+ZipIntegrity.Sha256(bytes)};
                    if(type==0xf01e && contentLength<=Math.Min(previewBudget,128*1024)){
                        previewBudget-=contentLength;
                        var raster=RasterPreview.Capture(bytes,"A",128*1024,token);
                        if(raster.status=="Captured")picture.Preview=raster.base64;
                        else Incomplete=true;
                    }
                    return picture;
                }
                return null;
            }
            private DocumentPicture ReadMetafile(byte[] source,int record,int end,int type){
                const int headerLength=34;
                int instance=U16(source,record)>>4;
                int baseInstance=type==0xf01a?0x3d4:0x216;
                if(instance!=baseInstance && instance!=baseInstance+1)return null;
                int header=record+8+(instance==baseInstance?16:32);
                Require(header<=end-headerLength,"Truncated DOC metafile header.");
                int length=I32(source,header),stored=I32(source,header+28);
                int content=header+headerLength;
                Require(length>0 && length<=contentBudget && stored==end-content,"Invalid DOC metafile size.");
                byte[] bytes=new byte[length];
                token.ThrowIfCancellationRequested();
                if(source[header+32]==254){
                    Require(stored==length,"Invalid uncompressed DOC metafile size.");
                    Buffer.BlockCopy(source,content,bytes,0,length);
                }else if(source[header+32]==0){
                    // OfficeArt uses zlib framing. DeflateStream on Windows PowerShell expects its payload.
                    Require(stored>=6 && (source[content]&15)==8 &&
                        ((source[content]<<8)+source[content+1])%31==0 && (source[content+1]&32)==0,"Invalid DOC metafile compression header.");
                    using(var stream=new MemoryStream(source,content+2,stored-6,false))
                    using(var deflate=new DeflateStream(stream,CompressionMode.Decompress)){
                        int read=0;
                        while(read<length){
                            token.ThrowIfCancellationRequested();
                            int count=deflate.Read(bytes,read,Math.Min(65536,length-read));
                            Require(count>0,"Truncated DOC metafile.");
                            read+=count;
                        }
                        Require(deflate.ReadByte()==-1,"DOC metafile exceeded declared size.");
                    }
                }else return null;
                Require(type==0xf01a?length>=88 && I32(bytes,0)==1 && I32(bytes,40)==0x464d4520:
                    length>=18 && (I32(bytes,0)==unchecked((int)0x9ac6cdd7) || U16(bytes,2)==9),"Invalid DOC metafile signature.");
                contentBudget-=length;
                string format=type==0xf01a?"EMF":"WMF";
                return new DocumentPicture{Evidence="Imagem "+format+" SHA-256: "+ZipIntegrity.Sha256(bytes)};
            }
        }
        private static int OfficeArtEnd(byte[] source,int start,int limit){
            Require(start>=0 && start<=limit-8,"Truncated DOC OfficeArt record.");
            int size=I32(source,start+4);
            Require(size>=0 && size<=limit-start-8,"Invalid DOC OfficeArt record size.");
            return start+8+size;
        }
        private sealed class OfficeShape {
            public WordRectangle? Anchor,GroupCoordinates;
            public bool FlipH,FlipV;
            public double Rotation;
            public int ShapeType;
            public Dictionary<int,int> Appearance;
            public readonly List<int> Children=new List<int>();
        }
        private sealed class AnchoredPictures {
            private readonly byte[] drawing,word;
            private readonly DocumentPictures pictures;
            private readonly CancellationToken token;
            private readonly List<int> stores=new List<int>();
            private readonly Dictionary<int,int> bindings=new Dictionary<int,int>();
            private readonly Dictionary<int,OfficeShape> shapes=new Dictionary<int,OfficeShape>();
            private readonly Dictionary<int,int> textBindings=new Dictionary<int,int>();
            private readonly Dictionary<int,DocumentPicture> cache=new Dictionary<int,DocumentPicture>();
            private int records;
            public bool Incomplete {get;private set;}
            public bool AppearanceIncomplete {get;private set;}
            public AnchoredPictures(byte[] drawing,byte[] word,DocumentPictures pictures,CancellationToken token){
                this.drawing=drawing;this.word=word;this.pictures=pictures;this.token=token;
                if(drawing.Length==0)return;
                int groupEnd=OfficeArtEnd(drawing,0,drawing.Length);
                Require(U16(drawing,2)==0xf000,"DOC drawing group is missing.");
                ReadContainer(8,groupEnd,0,false);
                int offset=groupEnd;
                var areas=new HashSet<byte>();
                while(offset<drawing.Length){
                    byte area=drawing[offset++];
                    Require(area<=1 && areas.Add(area),"Invalid DOC drawing area.");
                    int end=OfficeArtEnd(drawing,offset,drawing.Length);
                    Require(U16(drawing,offset+2)==0xf002,"DOC drawing area header is missing.");
                    ReadContainer(offset+8,end,0,false);
                    offset=end;
                }
            }
            private void ReadContainer(int start,int end,int depth,bool store,int parent=0){
                Require(depth<=32,"DOC drawing nesting budget exceeded.");
                for(int offset=start;offset<end;){
                    token.ThrowIfCancellationRequested();
                    Require(++records<=24000,"DOC drawing record budget exceeded.");
                    int next=OfficeArtEnd(drawing,offset,end),type=U16(drawing,offset+2);
                    if(store){
                        // The OfficeArt image identifier is the one-based position in this store.
                        stores.Add(type==0xf007?offset:-1);
                    }else if(type==0xf001 || type==0xf002){
                        ReadContainer(offset+8,next,depth+1,type==0xf001,parent);
                    }else if(type==0xf003){
                        int group=offset+8;
                        int groupEnd=OfficeArtEnd(drawing,group,next);
                        Require(U16(drawing,group+2)==0xf004,"Missing OfficeArt group properties.");
                        int id=ReadShape(group+8,groupEnd);
                        if(id>0 && parent>0)shapes[parent].Children.Add(id);
                        ReadContainer(groupEnd,next,depth+1,false,id);
                    }else if(type==0xf004){
                        int id=ReadShape(offset+8,next);
                        if(parent>0 && id>0)shapes[parent].Children.Add(id);
                    }
                    offset=next;
                }
            }
            private int ReadShape(int start,int end){
                int id=0,image=0,textId=0;
                var shape=new OfficeShape();
                for(int offset=start;offset<end;){
                    token.ThrowIfCancellationRequested();
                    Require(++records<=24000,"DOC drawing record budget exceeded.");
                    int next=OfficeArtEnd(drawing,offset,end),type=U16(drawing,offset+2);
                    if(type==0xf009 && next-offset>=24)shape.GroupCoordinates=ReadRectangle(offset+8);
                    if(type==0xf00f && next-offset>=24)shape.Anchor=ReadRectangle(offset+8);
                    if(type==0xf00a && next-offset>=16){
                        id=I32(drawing,offset+8);
                        shape.ShapeType=U16(drawing,offset)>>4;
                        int flags=I32(drawing,offset+12);
                        shape.FlipH=(flags&64)!=0;shape.FlipV=(flags&128)!=0;
                    }
                    if(type==0xf00b || type==0xf121 || type==0xf122){
                        int count=U16(drawing,offset)>>4;
                        Require(count<=(next-offset-8)/6,"Invalid DOC drawing properties.");
                        for(int entry=offset+8;entry<offset+8+6*count;entry+=6){
                            // pib is an OfficeArt BStore index. Complex/external properties stay inert.
                            int property=U16(drawing,entry),value=I32(drawing,entry+2);
                            if(property==0x4104)image=value;
                            if(property==0x0080)textId=value;
                            if(property==0x0004)shape.Rotation=value/65536.0;
                            switch(property){
                                case 0x0180:case 0x0181:case 0x0182:case 0x0183:case 0x0184:case 0x01bf:
                                case 0x01c0:case 0x01c1:case 0x01cb:case 0x01ce:case 0x01d0:case 0x01d1:case 0x01ff:
                                    if(shape.Appearance==null)shape.Appearance=new Dictionary<int,int>();
                                    shape.Appearance[property]=value;
                                    break;
                            }
                        }
                    }
                    offset=next;
                }
                if(id>0){
                    Require(!shapes.ContainsKey(id),"Duplicate DOC drawing shape ID.");
                    shapes.Add(id,shape);
                }
                if(id>0 && textId!=0){
                    Require(!textBindings.ContainsKey(id),"Duplicate DOC text shape id.");
                    textBindings.Add(id,textId);
                }
                if(id>0 && image>0){
                    Require(!bindings.ContainsKey(id),"Duplicate DOC drawing shape id.");
                    bindings.Add(id,image);
                }
                return id;
            }
            private WordRectangle ReadRectangle(int offset){
                int x=I32(drawing,offset),y=I32(drawing,offset+4);
                return new WordRectangle(x,y,(long)I32(drawing,offset+8)-x,(long)I32(drawing,offset+12)-y);
            }
            public void GroupEvidence(int root,WordRectangle anchor,string location,Dictionary<string,string> output,
                Dictionary<string,string> previews){
                OfficeShape group;
                if(!shapes.TryGetValue(root,out group))return;
                DescribeAppearance(group,location,output);
                if(!group.GroupCoordinates.HasValue){
                    if(group.Rotation!=0 || group.FlipH || group.FlipV)
                        output[location+" / Geometria efetiva"]=WordAffine.Map(new WordRectangle(0,0,1,1),anchor,
                            group.Rotation,group.FlipH,group.FlipV).Corners()+" twips";
                    return;
                }
                var transform=WordAffine.Map(group.GroupCoordinates.Value,anchor,group.Rotation,group.FlipH,group.FlipV);
                AppendGroup(group,transform,location,output,previews,0);
            }
            private void AppendGroup(OfficeShape group,WordAffine parent,string location,Dictionary<string,string> output,
                Dictionary<string,string> previews,int depth){
                Require(depth<32,"DOC group transform nesting budget exceeded.");
                int order=0;
                foreach(int id in group.Children){
                    token.ThrowIfCancellationRequested();
                    var shape=shapes[id];
                    Require(output.Count<24000,"DOC group evidence budget exceeded.");
                    string label=location+" / Elemento "+(++order);
                    DescribeAppearance(shape,label,output);
                    if(!shape.Anchor.HasValue){Incomplete=true;continue;}
                    var source=shape.GroupCoordinates??new WordRectangle(0,0,1,1);
                    var transform=WordAffine.Map(source,shape.Anchor.Value,shape.Rotation,shape.FlipH,shape.FlipV).Then(parent);
                    if(shape.GroupCoordinates.HasValue){
                        AppendGroup(shape,transform,label,output,previews,depth+1);
                    }else{
                        string key=label+" / Geometria efetiva";
                        output[key]=transform.Corners()+" twips";
                        var picture=Find(id);
                        if(picture!=null){
                            string image=label+" / Imagem";
                            output[image]=picture.Evidence;
                            if(picture.Preview!=null){previews[image]=picture.Preview;previews[key]=picture.Preview;}
                        }
                    }
                }
            }
            private void DescribeAppearance(OfficeShape shape,string location,Dictionary<string,string> output){
                if(shape.ShapeType!=0 && !shape.GroupCoordinates.HasValue)
                    output[location+" / Tipo de forma"]=shape.ShapeType.ToString(System.Globalization.CultureInfo.InvariantCulture);
                var props=shape.Appearance;
                if(props==null)return;
                bool fill=IsOfficeArtEnabled(props,0x01bf,4),line=IsOfficeArtEnabled(props,0x01ff,3);
                if(!fill)output[location+" / Preenchimento"]="nenhum";
                if(!line)output[location+" / Contorno"]="nenhum";
                int value;
                if(fill){
                    if(props.TryGetValue(0x0180,out value) && value!=0){
                        output[location+" / Tipo de preenchimento"]=value.ToString(System.Globalization.CultureInfo.InvariantCulture);
                        if(value>1)AppearanceIncomplete=true;
                    }
                    AddColor(props,0x0181,location+" / Cor de preenchimento",output);
                    if(props.TryGetValue(0x0180,out value) && value!=0)AddColor(props,0x0183,location+" / Cor de fundo",output);
                    AddOpacity(props,0x0182,location+" / Opacidade de preenchimento",output);
                    AddOpacity(props,0x0184,location+" / Opacidade de fundo",output);
                }
                if(line){
                    AddColor(props,0x01c0,location+" / Cor de contorno",output);
                    AddOpacity(props,0x01c1,location+" / Opacidade de contorno",output);
                    if(props.TryGetValue(0x01cb,out value) && value!=9525)
                        output[location+" / Largura de contorno"]=value.ToString(System.Globalization.CultureInfo.InvariantCulture)+" EMU";
                    foreach(var item in OfficeArtLineDecorations){
                        if(props.TryGetValue(item.Key,out value) && value!=0)
                            output[location+" / "+item.Value]=value.ToString(System.Globalization.CultureInfo.InvariantCulture);
                    }
                }
            }
            private static readonly KeyValuePair<int,string>[] OfficeArtLineDecorations={
                new KeyValuePair<int,string>(0x01ce,"Traço do contorno"),new KeyValuePair<int,string>(0x01d0,"Seta inicial"),
                new KeyValuePair<int,string>(0x01d1,"Seta final")
            };
            private static bool IsOfficeArtEnabled(Dictionary<int,int> properties,int id,int bit){
                int value;
                return !properties.TryGetValue(id,out value) || (value&(1<<(bit+16)))==0 || (value&(1<<bit))!=0;
            }
            private void AddColor(Dictionary<int,int> properties,int id,string key,Dictionary<string,string> output){
                int value;
                if(!properties.TryGetValue(id,out value))return;
                uint mode=(uint)value>>24;
                if(mode==0 || mode==2){output[key]=DocColor(value&0xffffff);return;}
                output[key]="referência de cor sem resolução visual";
                AppearanceIncomplete=true;
            }
            private static void AddOpacity(Dictionary<int,int> properties,int id,string key,Dictionary<string,string> output){
                int value;
                if(properties.TryGetValue(id,out value) && value!=65536)
                    output[key]=(value/65536.0).ToString("P2",System.Globalization.CultureInfo.InvariantCulture);
            }
            public IEnumerable<KeyValuePair<int,string>> AnchoredShapes(int root){
                var pending=new Stack<KeyValuePair<int,string>>();
                pending.Push(new KeyValuePair<int,string>(root,""));
                int count=0;
                while(pending.Count>0){
                    token.ThrowIfCancellationRequested();
                    Require(++count<=24000,"DOC text shape chain budget exceeded.");
                    var item=pending.Pop();
                    yield return item;
                    OfficeShape shape;
                    if(!shapes.TryGetValue(item.Key,out shape))continue;
                    for(int i=shape.Children.Count-1;i>=0;i--){
                        string child="elemento "+(i+1).ToString(System.Globalization.CultureInfo.InvariantCulture);
                        pending.Push(new KeyValuePair<int,string>(shape.Children[i],item.Value.Length==0?child:item.Value+" / "+child));
                    }
                }
            }
            public int TextId(int shape){
                int id;
                return textBindings.TryGetValue(shape,out id)?id:0;
            }
            public DocumentPicture Find(int shape){
                int index;
                if(!bindings.TryGetValue(shape,out index))return null;
                DocumentPicture picture;
                if(cache.TryGetValue(index,out picture))return picture;
                picture=null;
                if(index<=stores.Count && stores[index-1]>=0){
                    try{picture=pictures.ReadImage(drawing,stores[index-1],drawing.Length,word);}
                    catch(InvalidDataException){picture=null;}
                }
                if(picture==null)Incomplete=true;
                cache.Add(index,picture);
                return picture;
            }
        }
        private sealed class FieldProjection {
            public bool ShowsResult;
            public readonly StringBuilder Instruction=new StringBuilder();
        }
        private static string LiteralHyperlink(string instruction) {
            const string kind="HYPERLINK";
            string value=instruction.Trim();
            if(!value.StartsWith(kind,StringComparison.OrdinalIgnoreCase) || value.Length<=kind.Length || !Char.IsWhiteSpace(value[kind.Length]))return null;
            value=value.Substring(kind.Length).TrimStart();
            if(value.Length>3 && value[0]==92 && Char.ToLowerInvariant(value[1])=='l' && Char.IsWhiteSpace(value[2]))
                value="#"+value.Substring(3).TrimStart().Trim('"');
            else if(value.Length>0 && value[0]=='"'){
                int end=value.IndexOf('"',1);
                if(end<0)return null;
                value=value.Substring(1,end-1);
            }else{
                int length=0;while(length<value.Length && !Char.IsWhiteSpace(value[length]))length++;
                value=value.Substring(0,length);
            }
            return value.Length>0?value:null;
        }
        private static int U16(byte[] data,int offset) {
            Require(offset>=0 && offset<=data.Length-2,"Truncated Word binary field.");
            return data[offset]|(data[offset+1]<<8);
        }
        private static int I32(byte[] data,int offset) {
            return U16(data,offset)|(U16(data,offset+2)<<16);
        }
        public static bool IsEncryptedOpenXml(byte[] bytes,int maxBytes,CancellationToken token){
            if(!LegacyWorkbook.HasSignature(bytes))return false;
            var compound=new LegacyWorkbook.Compound(bytes,maxBytes,token);
            return compound.ContainsStream("EncryptionInfo") && compound.ContainsStream("EncryptedPackage");
        }
        public static string MainText(byte[] bytes,int maxBytes,CancellationToken token) {
            var result=Observe(bytes,maxBytes,token);
            return result.Stories.Length==0||result.Stories[0].Label!="Corpo"?"":result.Stories[0].Text;
        }
        public static LegacyWordObservation Observe(byte[] bytes,int maxBytes,CancellationToken token) {
            var compound=new LegacyWorkbook.Compound(bytes,maxBytes,token);
            var word=compound.ReadStream("WordDocument");
            var version=U16(word,2);
            Require(U16(word,0)==0xa5ec && version>=0x00c1 && version<=0x0112,"Unsupported Word binary generation.");
            var flags=U16(word,10);
            Require((flags&0x8100)==0,"Encrypted or obfuscated DOC.");
            var longs=checked(34+2*U16(word,32));
            Require(U16(word,longs)>=11,"Incomplete Word FIB long fields.");
            var lengths=new int[8];
            int textCount=0;
            for(int index=0;index<lengths.Length;index++){
                lengths[index]=I32(word,longs+2+(3+index)*4);
                Require(lengths[index]>=0 && lengths[index]<=2*1024*1024-textCount,"DOC story character budget exceeded.");
                textCount+=lengths[index];
            }
            var pairs=checked(longs+2+4*U16(word,longs));
            Require(U16(word,pairs)>33,"Missing Word piece table reference.");
            var offset=I32(word,pairs+2+33*8);
            var size=I32(word,pairs+2+33*8+4);
            var table=compound.ReadStream((flags&0x0200)!=0?"1Table":"0Table");
            Require(offset>=0 && size>=5 && offset<=table.Length-size,"Invalid Word piece table bounds.");
            int end=offset+size;
            while(offset<end && table[offset]==1) {
                var length=U16(table,offset+1);
                Require(offset<=end-3-length,"Invalid Word property run.");
                offset+=3+length;
            }
            Require(offset<=end-5 && table[offset]==2,"Word piece table absent.");
            var pieceSize=I32(table,offset+1);
            Require(pieceSize>=4 && (pieceSize-4)%12==0 && pieceSize==end-offset-5,"Invalid Word piece table size.");
            var pieces=(pieceSize-4)/12;
            Require(pieces<=100000,"DOC piece limit exceeded.");
            var positions=offset+5;
            var info=positions+(pieces+1)*4;
            var text=new StringBuilder(textCount);
            var layout=new List<Piece>();
            Require(I32(table,positions)==0,"Invalid DOC initial character position.");
            for(int i=0;i<pieces && text.Length<textCount;i++) {
                token.ThrowIfCancellationRequested();
                var start=I32(table,positions+4*i);
                var stop=I32(table,positions+4*(i+1));
                Require(start==text.Length && stop>start,"Discontinuous DOC character positions.");
                var count=Math.Min(stop,textCount)-start;
                var fc=I32(table,info+8*i+2);
                bool compressed=(fc&0x40000000)!=0;
                int physical=fc&0x3fffffff;
                if(compressed)physical/=2;
                int width=compressed?1:2;
                Require(physical<=word.Length-count*width,"DOC piece outside document stream.");
                layout.Add(new Piece{Cp=start,Count=count,Fc=physical,Width=width});
                if(compressed) {
                    for(int j=0;j<count;j++){
                        byte ch=word[physical+j];text.Append(ch>=0x80&&ch<=0x9f?CompressedMap[ch-0x80]:(char)ch);
                    }
                } else {
                    for(int j=0;j<count;j++)text.Append((char)U16(word,physical+j*2));
                }
            }
            Require(text.Length==textCount,"DOC main story only partially captured.");
            var stories=new List<LegacyWordStory>();
            var diagnostics=new List<string>();
            var sections=new Dictionary<string,string>(StringComparer.Ordinal);
            var metadata=new Dictionary<string,string>(StringComparer.Ordinal);
            var shapePreviews=new Dictionary<string,string>(StringComparer.Ordinal);
            var dataStream=new Lazy<byte[]>(()=>compound.TryReadStream("Data"));
            var styles=new LegacyStyles();
            try{styles=ReadStyleSheet(ReadFibTable(word,table,pairs,1),token);}
            catch(InvalidDataException){diagnostics.Add("DOC: folha de estilos indisponivel ou incompleta.");}
            try{styles.ReadFonts(ReadFibTable(word,table,pairs,15));}
            catch(InvalidDataException){diagnostics.Add("DOC: tabela de fontes indisponivel ou invalida.");}
            try{styles.Lists=ReadLegacyLists(word,table,pairs,token);}
            catch(InvalidDataException){diagnostics.Add("DOC: estrutura de listas indisponivel ou invalida.");}
            List<FormatSpan> characterSpans=new List<FormatSpan>(),paragraphSpans=new List<FormatSpan>();
            try{characterSpans=ReadFormatting(word,ReadFibTable(word,table,pairs,12),layout,false,dataStream,token);}
            catch(InvalidDataException){diagnostics.Add("DOC: formatacao de caracteres parcialmente interpretada.");}
            try{paragraphSpans=ReadFormatting(word,ReadFibTable(word,table,pairs,13),layout,true,dataStream,token);}
            catch(InvalidDataException){diagnostics.Add("DOC: formatacao de paragrafos parcialmente interpretada.");}
            byte[] data=null;
            if(characterSpans.Exists(span=>span.PictureOffset>=0 && !span.NonPictureObject)){
                try{data=dataStream.Value;}
                catch(InvalidDataException){diagnostics.Add("DOC: stream de imagens indisponivel.");}
            }
            var pictures=new DocumentPictures(data,token);
            AnchoredPictures anchored=null;
            try{anchored=new AnchoredPictures(ReadFibTable(word,table,pairs,50),word,pictures,token);}
            catch(InvalidDataException){diagnostics.Add("DOC: inventario OfficeArt parcialmente interpretado.");}
            string logicalText=text.ToString();
            int storyStart=0;
            string[] labels={"Corpo","Nota de rodape","Cabecalho/rodape","Macro","Comentario","Nota final","Caixa de texto","Caixa de texto de cabecalho"};
            int[] indexes={-1,3,11,-1,5,47,-1,-1};
            byte[] empty=new byte[0];
            for(int index=0;index<lengths.Length;index++){
                int length=lengths[index],start=storyStart;
                storyStart+=length;
                if(index==3){
                    if(length>0)diagnostics.Add("DOC: secao de macros ignorada.");
                    continue;
                }
                if(length==0 && index!=0)continue;
                string story=logicalText.Substring(start,length);
                if(index==6 || index==7){
                    try{
                        int textIndex=index==6?56:58,anchorIndex=index==6?40:41,breakIndex=index==6?75:76;
                        var boxes=ReadTextBoxes(ReadFibTable(word,table,pairs,textIndex),ReadFibTable(word,table,pairs,anchorIndex),
                            ReadFibTable(word,table,pairs,breakIndex),length,index==7,anchored,token);
                        if(boxes.Count!=0){
                            int order=0;
                            foreach(var box in boxes){
                                string label=labels[index]+" "+(++order);
                                AddStory(stories,label,story.Substring(box.Start,box.End-box.Start),false,start+box.Start,characterSpans,paragraphSpans,pictures,styles,token);
                                var captured=stories[stories.Count-1];
                                captured.Anchor=box.Anchor;
                                if(box.SegmentStarts!=null){
                                    foreach(var paragraph in captured.Paragraphs){
                                        int position=BoxPosition(box.SegmentStarts,paragraph.SourceStart-start,true)-1;
                                        if(position>=0 && position<box.LinkedAnchors.Count)
                                            paragraph.TextBoxLocation="posição "+(position+1)+" · "+box.LinkedAnchors[position].Value;
                                    }
                                    captured.Anchor=null;
                                }
                                if(box.Sequence!=null)sections[label+" / Ancoras da cadeia"]=box.Sequence;
                            }
                            continue;
                        }
                        diagnostics.Add("DOC: texto das caixas agrupado sem indice individual utilizavel.");
                    }catch(InvalidDataException){
                        diagnostics.Add("DOC: caixas de texto com referencias ou sequencia invalidas.");
                    }
                }
                byte[] boundaries=empty;
                if(indexes[index]>=0){
                    try{boundaries=ReadFibTable(word,table,pairs,indexes[index]);}
                    catch(InvalidDataException){diagnostics.Add("DOC: indice indisponivel para "+labels[index]+".");}
                }
                // PlcffndTxt, PlcfandTxt, PlcfendTxt and PlcfHdd are arrays
                // of CPs relative to the start of their respective story.
                if(IsStoryBoundaryTable(boundaries,length,index==2)){
                    int count=boundaries.Length/4-1;
                    int[] references=null;
                    if(index==1 || index==5){
                        try{references=ReadNoteReferences(ReadFibTable(word,table,pairs,index==1?2:46),lengths[0]);}
                        catch(InvalidDataException){diagnostics.Add("DOC: referencias de nota invalidas.");}
                    }
                    if(index==2 && I32(boundaries,count*4)>length)count--; // terminal header PLC sentinel
                    for(int part=0;part<count;part++){
                        int first=I32(boundaries,part*4),last=Math.Min(length,I32(boundaries,(part+1)*4));
                        if(first>=last)continue;
                        if(index==2 && part<6)continue; // note separators, not page headers
                        string label=labels[index]+" "+(part+1).ToString(System.Globalization.CultureInfo.InvariantCulture);
                        if(index==2){
                            string[] roles={"Cabecalho par","Cabecalho impar","Rodape par","Rodape impar","Cabecalho inicial","Rodape inicial"};
                            int contentIndex=part-6;
                            label=roles[contentIndex%6]+" / secao "+(contentIndex/6+1);
                        }
                        AddStory(stories,label,story.Substring(first,last-first),index==4,start+first,characterSpans,paragraphSpans,pictures,styles,token);
                        if(references!=null && part<references.Length)stories[stories.Count-1].ReferenceCharacter=references[part];
                    }
                }else{
                    if(indexes[index]>=0)diagnostics.Add("DOC: regioes agrupadas, sem indice individual de "+labels[index]+".");
                    AddStory(stories,labels[index],story,index==4,start,characterSpans,paragraphSpans,pictures,styles,token);
                }
            }
            if(styles.TableStylesIncomplete)diagnostics.Add("DOC: estilo ou condição de tabela parcialmente interpretados.");
            if(styles.ListsIncomplete)diagnostics.Add("DOC: nivel de lista sem definicao verificada.");
            if(styles.Incomplete)diagnostics.Add("DOC: heranca de um ou mais estilos indisponivel.");
            if(pictures.Incomplete)diagnostics.Add("DOC: uma ou mais imagens inline indisponiveis ou em formato nao suportado.");
            try{ReadSections(word,ReadFibTable(word,table,pairs,6),sections,token);}
            catch(InvalidDataException){diagnostics.Add("DOC: limites ou propriedades da secao invalidos.");}
            foreach(int section in new int[]{40,41}){
                string area=section==40?"Corpo":"Cabecalhos e rodapes";
                try{ReadShapeAnchors(ReadFibTable(word,table,pairs,section),area,section==41,sections,anchored,shapePreviews,token);}
                catch(InvalidDataException){diagnostics.Add("DOC: ancoras de formas invalidas em "+area+".");}
            }
            if(anchored!=null && anchored.Incomplete)diagnostics.Add("DOC: uma ou mais imagens ancoradas indisponiveis ou em formato nao suportado.");
            if(anchored!=null && anchored.AppearanceIncomplete)diagnostics.Add("DOC: aparência de uma ou mais formas parcialmente interpretada.");
            try{
                byte[] summary=compound.TryReadStream("\u0005SummaryInformation");
                if(summary!=null)ReadSummary(summary,metadata);
            }catch(InvalidDataException){diagnostics.Add("DOC: metadados administrativos invalidos ou nao suportados.");}
            var revisions=new List<string>();
            foreach(var span in characterSpans){
                if(!span.Inserted && !span.Deleted)continue;
                Require(revisions.Count<12000,"Too many DOC revision ranges.");
                string kind=span.Deleted?"Removido":"Inserido";
                revisions.Add(kind+": "+VisibleText(logicalText.Substring(span.Start,span.End-span.Start),token));
            }
            if(revisions.Count>0)metadata["Revisoes registradas"]=String.Join("\n",revisions.ToArray());
            return new LegacyWordObservation{Stories=stories.ToArray(),Sections=sections,ShapePreviews=shapePreviews,Metadata=metadata,Diagnostics=diagnostics.ToArray()};
        }
        private static void AddStory(List<LegacyWordStory> stories,string label,string value,bool administrative,int start,
            List<FormatSpan> characters,List<FormatSpan> paragraphs,DocumentPictures pictures,LegacyStyles styles,CancellationToken token){
            Require(stories.Count<12000,"DOC story count exceeds budget.");
            if(administrative){
                stories.Add(new LegacyWordStory{Label=label,Text=VisibleText(value,token),Administrative=true,Paragraphs=new LegacyWordParagraph[0]});
                return;
            }
            var result=ProjectParagraphs(value,start,characters,paragraphs,pictures,styles,token);
            var readable=new List<string>();
            foreach(var paragraph in result)readable.Add(paragraph.Text);
            stories.Add(new LegacyWordStory{Label=label,Text=String.Join("\n",readable.ToArray()),Paragraphs=result});
        }
        private static int FirstSpan(List<FormatSpan> spans,int cp){
            int first=0,last=spans.Count;
            while(first<last){
                int mid=first+(last-first)/2;
                if(spans[mid].End<=cp)first=mid+1;
                else last=mid;
            }
            return first;
        }
        private static LegacyWordParagraph[] ProjectParagraphs(string source,int firstCp,List<FormatSpan> characters,List<FormatSpan> paragraphs,DocumentPictures pictures,LegacyStyles styles,CancellationToken token){
            int charIndex=FirstSpan(characters,firstCp),paraIndex=FirstSpan(paragraphs,firstCp);
            var result=new List<LegacyWordParagraph>();
            var text=new StringBuilder();
            var runs=new List<LegacyWordRun>();
            var fields=new Stack<FieldProjection>();
            var objects=new List<string>();
            int hidden=0,tableCount=0,paragraphStart=firstCp;
            var tables=new List<TablePosition>();
            FormatSpan paragraphProperties=null,lastChp=null,lastPap=null;
            string preview=null,characterFormat=null;
            SortedDictionary<string,string> characterProperties=null;
            for(int i=0;i<source.Length;i++){
                if((i&4095)==0)token.ThrowIfCancellationRequested();
                int cp=firstCp+i;
                while(charIndex<characters.Count && characters[charIndex].End<=cp)charIndex++;
                while(paraIndex<paragraphs.Count && paragraphs[paraIndex].End<=cp)paraIndex++;
                var chp=charIndex<characters.Count && characters[charIndex].Start<=cp?characters[charIndex]:null;
                var pap=paraIndex<paragraphs.Count && paragraphs[paraIndex].Start<=cp?paragraphs[paraIndex]:null;
                if(pap!=null)paragraphProperties=pap;
                if(chp!=null && chp.Deleted)continue;
                char ch=source[i];
                if(ch==0x13){fields.Push(new FieldProjection());hidden++;continue;}
                if(ch==0x14 && fields.Count>0){
                    var field=fields.Peek();
                    if(!field.ShowsResult){
                        field.ShowsResult=true;hidden--;
                        string target=LiteralHyperlink(field.Instruction.ToString());
                        if(target!=null && hidden==0)objects.Add("Hyperlink: "+target);
                    }
                    continue;
                }
                if(ch==0x15 && fields.Count>0){if(!fields.Pop().ShowsResult)hidden--;continue;}
                if(hidden>0){
                    if(fields.Count>0 && !fields.Peek().ShowsResult && fields.Peek().Instruction.Length<4096)fields.Peek().Instruction.Append(ch);
                    continue;
                }
                if(ch==1 && chp!=null && chp.PictureOffset>=0 && !chp.NonPictureObject){
                    var picture=pictures.Find(chp.PictureOffset);
                    if(picture!=null){
                        objects.Add(picture.Evidence);
                        if(preview==null)preview=picture.Preview;
                    }
                    continue;
                }
                if(ch=='\r' || ch==0x07){
                    AddParagraph(result,tables,ref tableCount,paragraphProperties,ch==0x07,text,runs,objects,preview,styles,paragraphStart);
                    paragraphStart=cp+1;
                    text.Length=0;runs.Clear();objects.Clear();paragraphProperties=null;preview=null;
                    continue;
                }
                if(ch!='\t' && ch!=0x0b && ch<0x20)continue;
                if(characterFormat==null || chp!=lastChp || pap!=lastPap){
                    characterFormat=styles.CharacterFormat(pap,chp,out characterProperties);lastChp=chp;lastPap=pap;
                }
                if(runs.Count!=0 && runs[runs.Count-1].Format==characterFormat)runs[runs.Count-1].Length++;
                else runs.Add(new LegacyWordRun{Start=text.Length,Length=1,Format=characterFormat,CharacterProperties=characterProperties});
                text.Append(ch==0x0b?'\u2028':ch);
            }
            if(text.Length>0 || objects.Count>0 || result.Count==0)
                AddParagraph(result,tables,ref tableCount,paragraphProperties,false,text,runs,objects,preview,styles,paragraphStart);
            foreach(var table in tables)table.Flush(styles,true);
            return result.ToArray();
        }
        private static void AddParagraph(List<LegacyWordParagraph> result,List<TablePosition> tables,ref int tableCount,
            FormatSpan properties,bool cellMark,StringBuilder text,List<LegacyWordRun> runs,List<string> objects,string preview,LegacyStyles styles,int paragraphStart){
            int depth=properties==null?0:properties.TableDepth;
            if(depth==0 && properties!=null && properties.InTable)depth=1;
            while(tables.Count>depth){tables[tables.Count-1].Flush(styles,true);tables.RemoveAt(tables.Count-1);}
            while(tables.Count<depth)tables.Add(new TablePosition(++tableCount));
            var table=depth==0?null:tables[depth-1];
            bool rowEnd=table!=null && (properties.RowEnd || properties.InnerRowEnd);
            if(!rowEnd || text.Length>0 || objects.Count>0){
                Require(result.Count<12000,"DOC paragraph budget exceeded.");
                SortedDictionary<string,string> paragraphProperties;
                var paragraph=new LegacyWordParagraph{Text=text.ToString(),Format=styles.ParagraphFormat(properties,out paragraphProperties),
                    Runs=runs.ToArray(),Objects=String.Join("\n",objects.ToArray()),Preview=preview,SourceStart=paragraphStart};
                if(table!=null){paragraph.ParagraphProperties=paragraphProperties;table.Add(paragraph,cellMark||properties.InnerCellEnd);}
                result.Add(paragraph);
            }
            if(rowEnd)table.NextRow(properties,styles);
        }
        private static List<FormatSpan> ReadFormatting(byte[] word,byte[] plc,List<Piece> pieces,bool paragraph,Lazy<byte[]> dataStream,CancellationToken token){
            var spans=new List<FormatSpan>();
            if(plc.Length==0)return spans;
            Require(plc.Length>=4 && (plc.Length-4)%8==0,"Malformed DOC formatting index.");
            int pages=(plc.Length-4)/8;
            Require(pages<=4096,"DOC formatting page budget exceeded.");
            var seen=new HashSet<int>();
            long checkedPieces=0;
            for(int i=0;i<pages;i++){
                token.ThrowIfCancellationRequested();
                int page=I32(plc,(pages+1+i)*4);
                Require(page>0 && page<=(word.Length-512)/512 && seen.Add(page),"Invalid DOC formatting page.");
                int start=page*512,end=start+511,count=word[end];
                int width=paragraph?13:1;
                int entries=start+(count+1)*4;
                Require(entries+count*width<=end,"Invalid DOC formatting index in page.");
                for(int j=0;j<count;j++){
                    int fcStart=I32(word,start+j*4),fcEnd=I32(word,start+(j+1)*4);
                    Require(fcStart>=0 && fcEnd>fcStart && fcEnd<=word.Length,"Invalid DOC formatting run bounds.");
                    int pointer=word[entries+j*width]*2;
                    if(pointer==0)continue;
                    int pos=start+pointer;
                    Require(pos>=entries+count*width && pos<end,"Invalid DOC formatting modifier location.");
                    int length=word[pos++],style=-1;
                    if(paragraph){
                        if(length==0){Require(pos<end,"Invalid DOC paragraph modifier.");length=word[pos++]*2;}
                        else length=length*2-1;
                        Require(length>=2 && pos<=end-length,"Invalid DOC paragraph style reference.");
                        style=U16(word,pos);pos+=2;length-=2;
                    }
                    Require(pos<=end-length,"Invalid DOC formatting modifier length.");
                    FormatSpan info;
                    if(paragraph && length==6 && (U16(word,pos)==0x6645 || U16(word,pos)==0x6646)){
                        var data=dataStream.Value;
                        int address=I32(word,pos+2);
                        Require(data!=null && address>=0 && address<=data.Length-2,"Missing extended DOC paragraph properties.");
                        int expanded=U16(data,address);address+=2;
                        Require(expanded<=data.Length-address && expanded<=8192,"Invalid extended DOC paragraph properties.");
                        info=DecodeFormatting(data,address,address+expanded);
                    }else info=DecodeFormatting(word,pos,pos+length);
                    if(paragraph && style!=0)info.Style=style;
                    if(info.Format.Length==0 && info.Style<0 && !info.Deleted && !info.Inserted && info.PictureOffset<0 &&
                        info.TableDepth==0 && !info.InTable && !info.RowEnd && !info.InnerCellEnd && !info.InnerRowEnd)continue;
                    foreach(var piece in pieces){
                        Require(++checkedPieces<=2000000,"DOC formatting projection budget exceeded.");
                        int first=Math.Max(piece.Fc,fcStart),last=Math.Min(piece.Fc+piece.Count*piece.Width,fcEnd);
                        if(first>=last)continue;
                        Require((first-piece.Fc)%piece.Width==0 && (last-piece.Fc)%piece.Width==0,"DOC format splits a character.");
                        spans.Add(new FormatSpan{
                            Start=piece.Cp+(first-piece.Fc)/piece.Width,End=piece.Cp+(last-piece.Fc)/piece.Width,
                            Format=info.Format,Deleted=info.Deleted,Inserted=info.Inserted,
                            PictureOffset=info.PictureOffset,NonPictureObject=info.NonPictureObject,
                            Properties=info.Properties,Style=info.Style,TableDepth=info.TableDepth,InTable=info.InTable,RowEnd=info.RowEnd,
                            InnerCellEnd=info.InnerCellEnd,InnerRowEnd=info.InnerRowEnd,CellGeometry=info.CellGeometry,
                            RowProperties=info.RowProperties,CellShading=info.CellShading,TableStyle=info.TableStyle,
                            TableConditions=info.TableConditions,TableStyleIncomplete=info.TableStyleIncomplete,TableLook=info.TableLook,
                            TableShading=info.TableShading,HasTableShading=info.HasTableShading,RowBand=info.RowBand,ColumnBand=info.ColumnBand,
                            CellProperties=info.CellProperties
                        });
                        Require(spans.Count<=60000,"DOC formatting run budget exceeded.");
                    }
                }
            }
            spans.Sort((left,right)=>left.Start.CompareTo(right.Start));
            for(int i=1;i<spans.Count;i++)Require(spans[i-1].End<=spans[i].Start,"Overlapping DOC formatting runs.");
            return spans;
        }
        private static FormatSpan DecodeFormatting(byte[] word,int pos,int end,bool conditional=false){
            var result=new FormatSpan();
            SortedDictionary<string,string> row=null;
            var properties=NewWordPropertyMap();
            var characters=conditional?NewWordPropertyMap():null;
            while(pos<end){
                Require(pos<=end-2,"Truncated DOC formatting opcode.");
                int code=U16(word,pos);
                pos+=2;
                var values=conditional && ((code>>10)&7)==2?characters:properties;
                // Table definitions have a two-byte length, unlike common variable modifiers.
                int size;
                if(code==0xd608 || code==0xd606){
                    Require(pos<=end-2,"Truncated DOC table modifier.");
                    size=checked(1+U16(word,pos));
                    Require(pos<=end-size,"Invalid DOC table modifier length.");
                }else size=SprmOperandSize(word,pos,end,code);
                if(code==0x9407 || code==0x9601 || code==0x9602 || code==0x3403 || code==0x3466 || code==0x3404){
                    if(row==null)row=NewWordPropertyMap();
                    switch(code){
                        case 0x9407:
                            int height=unchecked((short)U16(word,pos));
                            if(height==0)row["Altura da linha"]="automática";
                            else row["Altura da linha"]=Math.Abs(height)+" twips ("+(height<0?"exata":"mínima")+")";
                            break;
                        case 0x9601:row["Recuo da linha"]=unchecked((short)U16(word,pos))+" twips";break;
                        case 0x9602:row["Espaço entre células"]=2*U16(word,pos)+" twips";break;
                        case 0x3403:case 0x3466:row["Divisão da linha entre páginas"]=word[pos]==0?"permitida":"bloqueada";break;
                        case 0x3404:row["Linha de cabeçalho"]=word[pos]==0?"não":"sim";break;
                    }
                }
                switch(code){
                    case 0xd66a:
                        if(conditional){result.TableStyleIncomplete=true;break;}
                        ReadTableCondition(result,word,pos,pos+size);
                        break;
                    case 0x563a:result.TableStyle=U16(word,pos);break;
                    case 0x740a:result.TableLook=U16(word,pos+2)&0x07ff;break;
                    case 0x3488:result.RowBand=word[pos];break;
                    case 0x3489:result.ColumnBand=word[pos];break;
                    case 0x347c:case 0x347d:
                        if(row==null)row=NewWordPropertyMap();
                        SetCellAlignment(row,code==0x347c,word[pos]);
                        break;
                    case 0xd62c:case 0xd639:
                        if(size!=4 || !ValidCellRange(word,pos+1)){result.TableStyleIncomplete=true;break;}
                        for(int cell=word[pos+1];cell<word[pos+2];cell++)SetCellAlignment(CellProperties(result,cell),code==0xd62c,word[pos+3]);
                        break;
                    case 0xd47f:case 0xd680:case 0xd681:case 0xd682:case 0xd683:case 0xd684:case 0xd685:case 0xd686:
                        if(size!=9){result.TableStyleIncomplete=true;break;}
                        if(row==null)row=NewWordPropertyMap();
                        int side=code==0xd47f?0:code-0xd680+1;
                        row[DocBorderSides[side]]=ReadDocBorder(word,pos+1);
                        break;
                    case 0xd62f:
                        if(size!=12 || !ValidCellRange(word,pos+1)){result.TableStyleIncomplete=true;break;}
                        string border=ReadDocBorder(word,pos+4);
                        for(int cell=word[pos+1];cell<word[pos+2];cell++){
                            var cellProperties=CellProperties(result,cell);
                            int bits=word[pos+3];
                            int[] sideBits={1,4,2,8,16,32,64,128};
                            for(int index=0;index<sideBits.Length;index++)if((bits&sideBits[index])!=0)cellProperties[DocBorderSides[index]]=border;
                        }
                        break;
                    case 0xd687:
                        if(size==11){result.TableShading=ReadWordShading(word,pos+1);result.HasTableShading=true;}
                        else result.TableStyleIncomplete=true;
                        break;
                    case 0xd612:case 0xd616:case 0xd60c:
                        if(result.CellShading==null)result.CellShading=new string[63];
                        ApplyCellShading(result.CellShading,word,pos+1,pos+size,code==0xd612?0:code==0xd616?22:44);
                        break;
                    case 0x0800:result.Deleted=word[pos]==1;break;
                    case 0x0801:result.Inserted=word[pos]==1;break;
                    case 0x6a03:result.PictureOffset=I32(word,pos);break;
                    case 0x0806:case 0x080a:case 0x0856:result.NonPictureObject|=word[pos]==1;break;
                    case 0x4a30:result.Style=U16(word,pos);break;
                    case 0x4a4f:values["Fonte latina"]=U16(word,pos).ToString();break;
                    case 0x4a50:values["Fonte leste-asiática"]=U16(word,pos).ToString();break;
                    case 0x4a51:values["Fonte complementar"]=U16(word,pos).ToString();break;
                    case 0x4a5e:values["Fonte de escrita complexa"]=U16(word,pos).ToString();break;
                    case 0x460b:values[ListInstanceKey]=unchecked((short)U16(word,pos)).ToString(System.Globalization.CultureInfo.InvariantCulture);break;
                    case 0x260a:values[ListLevelKey]=word[pos].ToString(System.Globalization.CultureInfo.InvariantCulture);break;
                    case 0x0835:SetWordToggle(values,"Negrito",word[pos]);break;
                    case 0x0836:SetWordToggle(values,"Italico",word[pos]);break;
                    case 0x2a3e:values["Sublinhado"]=word[pos].ToString();break;
                    case 0x6870:
                        if(word[pos+3]==0)values["Cor"]="#"+word[pos].ToString("X2")+word[pos+1].ToString("X2")+word[pos+2].ToString("X2");
                        break;
                    case 0x4a43:values["Tamanho da fonte"]=(U16(word,pos)/2.0).ToString(System.Globalization.CultureInfo.InvariantCulture)+" pt";break;
                    case 0x2403:case 0x2461:values["Alinhamento"]=word[pos].ToString();break;
                    case 0x2416:result.InTable=word[pos]!=0;values["Em tabela"]=result.InTable?"sim":"nao";break;
                    case 0x2417:result.RowEnd=word[pos]!=0;break;
                    case 0x6649:result.TableDepth=I32(word,pos);break;
                    case 0x664a:
                        long depth=(long)result.TableDepth+I32(word,pos);
                        Require(depth>=0 && depth<=63,"Invalid DOC table nesting.");
                        result.TableDepth=(int)depth;break;
                    case 0x244b:result.InnerCellEnd=word[pos]!=0;break;
                    case 0x244c:result.InnerRowEnd=word[pos]!=0;break;
                    case 0xd608:result.CellGeometry=ReadCellGeometry(result,word,pos+2,pos+size);break;
                    case 0x840e:case 0x845d:values["Recuo à direita"]=unchecked((short)U16(word,pos))+" twips";break;
                    case 0x840f:case 0x845e:values["Recuo à esquerda"]=unchecked((short)U16(word,pos))+" twips";break;
                    case 0x8411:case 0x8460:values["Recuo da primeira linha"]=unchecked((short)U16(word,pos))+" twips";break;
                    case 0xa413:values["Espaco antes"]=U16(word,pos)+" twips";break;
                    case 0xa414:values["Espaco depois"]=U16(word,pos)+" twips";break;
                    case 0x9407:case 0x9601:case 0x9602:case 0x3403:case 0x3466:case 0x3404:break;
                    default:if(conditional)result.TableStyleIncomplete=true;break;
                }
                pos+=size;
            }
            Require(result.TableDepth>=0 && result.TableDepth<=63,"Invalid DOC table nesting.");
            result.Properties=properties;
            result.ConditionalCharacters=characters;
            result.RowProperties=row;
            result.Format=FormatWordProperties(properties);
            return result;
        }
        private static void ApplyCellShading(string[] cells,byte[] data,int start,int end,int first){
            int length=end-start;
            Require(length>=0 && length%10==0 && length/10<=22,"Invalid DOC row shading table.");
            for(int i=0;i<length/10 && first+i<cells.Length;i++){
                string shade=ReadWordShading(data,start+i*10);
                if(shade!=null)cells[first+i]=shade;
            }
        }
        private static readonly string[] DocBorderSides={"Borda superior","Borda inferior","Borda esquerda","Borda direita",
            "Borda horizontal interna","Borda vertical interna","Borda diagonal descendente","Borda diagonal ascendente"};
        private static bool ValidCellRange(byte[] data,int start){return data[start]<=data[start+1] && data[start+1]<=63;}
        private static SortedDictionary<string,string> CellProperties(FormatSpan result,int column){
            if(result.CellProperties==null)result.CellProperties=new Dictionary<int,SortedDictionary<string,string>>();
            SortedDictionary<string,string> properties;
            if(!result.CellProperties.TryGetValue(column,out properties))result.CellProperties.Add(column,properties=NewWordPropertyMap());
            return properties;
        }
        private static void SetCellAlignment(SortedDictionary<string,string> target,bool vertical,byte value){
            if(vertical){
                if(value<=2)target["Alinhamento vertical da célula"]=value==0?"superior":value==1?"central":"inferior";
            }else if(value<=1)target["Quebra do texto da célula"]=value==0?"permitida":"bloqueada";
        }
        private static string ReadDocBorder(byte[] data,int offset){
            int width=data[offset+4],type=data[offset+5],spacing=U16(data,offset+6);
            if(type==0 || I32(data,offset)==-1 && I32(data,offset+4)==-1)return "nenhuma";
            return DescribeDocBorder(width,type,DocColor(I32(data,offset)),spacing);
        }
        private static readonly string[] DocIndexedColors={"automático","#000000","#0000FF","#00FFFF","#00FF00","#FF00FF","#FF0000","#FFFF00",
            "#FFFFFF","#000080","#008080","#008000","#800080","#800000","#808000","#808080","#C0C0C0"};
        private static string DescribeDocBorder(int width,int type,string color,int flags){
            return String.Format(System.Globalization.CultureInfo.InvariantCulture,"tipo {0}, {1:0.###} pt, {2}, espaço {3} pt{4}",
                type,Math.Max(2,width)/8.0,color,flags&31,(flags&32)!=0?", sombra":"");
        }
        private static string ReadWordShading(byte[] data,int offset){
            int pattern=U16(data,offset+8),foreground=I32(data,offset),background=I32(data,offset+4);
            if((pattern==0 || pattern==65535) && foreground==-1 && background==-1)return null;
            return "Sombreamento: fundo "+DocColor(background)+
                (pattern==0?" (sólido)":"; padrão "+pattern+"; frente "+DocColor(foreground));
        }
        private static string DocColor(int value){
            if(((uint)value>>24)!=0)return "automático";
            return "#"+(value&255).ToString("X2")+((value>>8)&255).ToString("X2")+((value>>16)&255).ToString("X2");
        }
        private static string[] ReadCellGeometry(FormatSpan row,byte[] data,int start,int end){
            Require(start<end,"Missing DOC row cell count.");
            int count=data[start],boundaries=start+1,descriptors=boundaries+2*(count+1);
            Require(count<=63 && descriptors<=end,"Invalid DOC row cell boundaries.");
            var geometry=new string[count];
            for(int i=0;i<count;i++){
                int left=unchecked((short)U16(data,boundaries+2*i));
                int right=unchecked((short)U16(data,boundaries+2*(i+1)));
                int cell=descriptors+20*i;
                int merge=0;
                if(cell<=end-20){
                    merge=U16(data,cell)&0x63;
                    ReadCellBorders80(row,i,data,cell+4);
                }
                string horizontal=(merge&1)!=0?"início":((merge&2)!=0?"continuação":"nenhuma");
                string vertical=(merge&0x40)!=0?"início":((merge&0x20)!=0?"continuação":"nenhuma");
                geometry[i]=String.Format(System.Globalization.CultureInfo.InvariantCulture,
                    "Largura da célula: {0} twips\nMesclagem horizontal: {1}\nMesclagem vertical: {2}",
                    right-left,horizontal,vertical);
            }
            return geometry;
        }
        private static readonly int[] CellBorderOrder={0,2,1,3};
        private static void ReadCellBorders80(FormatSpan row,int column,byte[] data,int start){
            for(int edge=0;edge<4;edge++){
                int offset=start+edge*4,type=data[offset+1],color=data[offset+2];
                if(type==0 || I32(data,offset)==-1)continue;
                if(color>=DocIndexedColors.Length){row.TableStyleIncomplete=true;continue;}
                int flags=data[offset+3];
                if(edge<2)flags&=~32;
                var properties=CellProperties(row,column);
                string key=DocBorderSides[CellBorderOrder[edge]];
                // A wide-color modifier written earlier in the row already supplies this side.
                if(!properties.ContainsKey(key))properties.Add(key,DescribeDocBorder(data[offset],type,DocIndexedColors[color],flags));
            }
        }
        private sealed class TextBoxRange {
            public int Start,End,Drawing,Position=int.MaxValue;
            public string Anchor,Sequence;
            public int[] SegmentStarts;
            public readonly SortedDictionary<int,KeyValuePair<int,string>> LinkedAnchors=new SortedDictionary<int,KeyValuePair<int,string>>();
        }
        private static List<TextBoxRange> ReadTextBoxes(byte[] plc,byte[] anchors,byte[] breaks,int length,bool header,AnchoredPictures drawings,CancellationToken token){
            var output=new List<TextBoxRange>();
            if(plc.Length==0)return output;
            const int recordSize=22;
            Require(plc.Length>=4 && (plc.Length-4)%(4+recordSize)==0,"Invalid textbox story table.");
            int count=(plc.Length-4)/(4+recordSize),records=(count+1)*4;
            Require(count<=12000 && I32(plc,0)==0,"Invalid textbox story bounds.");
            var ranges=new TextBoxRange[count];
            var ids=new Dictionary<int,TextBoxRange>();
            for(int i=0;i<count;i++){
                token.ThrowIfCancellationRequested();
                int first=I32(plc,4*i),last=I32(plc,4*(i+1)),record=records+recordSize*i;
                Require(first>=0 && first<=length && first<=last,"Invalid textbox character positions.");
                // Word can put a document-wide terminal CP after the final reusable record.
                // That entry has no live textbox text.
                bool terminal=i==count-1 && first>=length-1 && I32(plc,record)==-1 && I32(plc,record+14)==0;
                if(terminal || U16(plc,record+8)!=0)continue;
                Require(last<=length+2,"Live textbox extends past its story.");
                if(first>=Math.Min(last,length))continue;
                var range=new TextBoxRange{Start=first,End=Math.Min(last,length),Drawing=I32(plc,record+14)};
                ranges[i]=range;output.Add(range);
                if(range.Drawing>0){
                    Require(!ids.ContainsKey(range.Drawing),"Duplicate textbox shape reference.");
                    ids.Add(range.Drawing,range);
                }
            }
            Require(I32(plc,count*4)>=length,"Unindexed DOC textbox text.");
            if(anchors.Length!=0){
                Require(anchors.Length>=4 && (anchors.Length-4)%30==0 && (anchors.Length-4)/30<=12000,"Invalid shape anchor table.");
                int total=(anchors.Length-4)/30,firstRecord=(total+1)*4,visits=0;
                for(int i=0;i<total;i++){
                    token.ThrowIfCancellationRequested();
                    int cp=I32(anchors,4*i),shape=I32(anchors,firstRecord+26*i);
                    Require(cp>=0 && cp<int.MaxValue && cp<=I32(anchors,4*(i+1)),"Invalid textbox anchor position.");
                    var family=drawings==null?new[]{new KeyValuePair<int,string>(shape,"")}:drawings.AnchoredShapes(shape);
                    foreach(var item in family){
                        Require(++visits<=24000,"DOC text shape association budget exceeded.");
                        int textId=drawings==null?0:drawings.TextId(item.Key);
                        TextBoxRange range;
                        string location="âncora no caractere "+(cp+1).ToString(System.Globalization.CultureInfo.InvariantCulture);
                        if(item.Value.Length>0)location+=" / "+item.Value;
                        if(textId==0){
                            if(ids.TryGetValue(item.Key,out range) && cp<range.Position){
                                range.Position=cp;range.Anchor=location;
                            }
                        }else{
                            int story=(int)((uint)textId>>16)-1,sequence=textId&65535;
                            Require(story>=0 && story<ranges.Length && ranges[story]!=null,"Dangling textbox story reference.");
                            range=ranges[story];
                            KeyValuePair<int,string> previous;
                            Require(sequence<12000,"DOC textbox continuation budget exceeded.");
                            if(range.LinkedAnchors.TryGetValue(sequence,out previous)){
                                // A shape can anchor the same header text in several page regions.
                                Require(header && previous.Key==item.Key,"Duplicate textbox continuation.");
                                continue;
                            }
                            range.LinkedAnchors.Add(sequence,new KeyValuePair<int,string>(item.Key,location));
                            if(sequence==0){range.Position=cp;range.Anchor=location;}
                        }
                    }
                }
            }
            int[] positions=ReadTextBoxBreaks(breaks,length,token);
            foreach(var box in output){
                var sequence=new List<string>();
                foreach(var entry in box.LinkedAnchors){
                    Require(entry.Key==sequence.Count,"Missing textbox continuation.");
                    sequence.Add(entry.Value.Value);
                }
                if(sequence.Count>1){
                    box.Sequence=String.Join(" → ",sequence.ToArray());
                    if(positions.Length>0){
                        int first=BoxPosition(positions,box.Start,false);
                        Require(first<=positions.Length-sequence.Count && positions[first]==box.Start,"Textbox segments missing from the break table.");
                        var starts=new int[sequence.Count];
                        for(int i=0;i<starts.Length;i++){
                            starts[i]=positions[first+i];
                            // An empty continuation can start exactly at the end of the text.
                            Require(starts[i]<=box.End,"Textbox break outside the linked story.");
                        }
                        box.SegmentStarts=starts;
                    }
                }
            }
            output.Sort((a,b)=>a.Position==b.Position?a.Start.CompareTo(b.Start):a.Position.CompareTo(b.Position));
            return output;
        }
        private static int BoxPosition(int[] values,int cp,bool afterEqual){
            int first=0,last=values.Length;
            while(first<last){
                int mid=first+(last-first)/2;
                if(values[mid]<cp || afterEqual && values[mid]==cp)first=mid+1;
                else last=mid;
            }
            return first;
        }
        private static int[] ReadTextBoxBreaks(byte[] plc,int length,CancellationToken token){
            if(plc.Length==0)return new int[0];
            const int descriptorSize=6;
            Require(plc.Length>=4 && (plc.Length-4)%(4+descriptorSize)==0,"Invalid textbox break table.");
            int count=(plc.Length-4)/(4+descriptorSize);
            Require(count<=12000,"Textbox break budget exceeded.");
            var positions=new int[count];
            int previous=-1;
            for(int i=0;i<=count;i++){
                token.ThrowIfCancellationRequested();
                int cp=I32(plc,4*i);
                Require(cp>=0 && cp>=previous && (i==count || cp<=length),"Invalid textbox break position.");
                if(i<count)positions[i]=cp;
                previous=cp;
            }
            return positions;
        }
        private static int[] ReadNoteReferences(byte[] plc,int bodyLength){
            if(plc.Length==0)return null;
            Require(plc.Length>=4 && (plc.Length-4)%6==0 && plc.Length<=4+6*12000,"Invalid DOC note reference table.");
            var references=new int[(plc.Length-4)/6];
            int previous=-1;
            for(int i=0;i<references.Length;i++){
                int cp=I32(plc,i*4);
                Require(cp>previous && cp<bodyLength,"Invalid DOC note reference character position.");
                references[i]=cp+1;
                previous=cp;
            }
            return references;
        }
        private static bool IsStoryBoundaryTable(byte[] bytes,int limit,bool header){
            if(bytes.Length<8 || bytes.Length%4!=0 || I32(bytes,0)!=0 || bytes.Length/4>12001)return false;
            int previous=0;
            for(int offset=4;offset<bytes.Length;offset+=4){
                int cp=I32(bytes,offset);
                int allowance=header&&offset==bytes.Length-4?2:1;
                if(cp<previous || (long)cp>(long)limit+allowance)return false;
                previous=cp;
            }
            return previous>=limit;
        }
        private static byte[] ReadFibTable(byte[] word,byte[] table,int pairs,int index){
            if(index>=U16(word,pairs))return new byte[0];
            int offset=I32(word,pairs+2+index*8),length=I32(word,pairs+6+index*8);
            if(length==0)return new byte[0];
            Require(offset>=0 && length>0 && length<=2*1024*1024 && offset<=table.Length-length,"DOC table bounds invalid.");
            var bytes=new byte[length];
            Buffer.BlockCopy(table,offset,bytes,0,length);
            return bytes;
        }
        private static void ReadSections(byte[] word,byte[] plc,Dictionary<string,string> output,CancellationToken token){
            if(plc.Length==0)return;
            Require(plc.Length>=4 && (plc.Length-4)%16==0 && plc.Length<=16*10000+4,"Invalid DOC section table.");
            int n=(plc.Length-4)/16;
            int records=(n+1)*4;
            for(int i=0;i<n;i++){
                token.ThrowIfCancellationRequested();
                Require(I32(plc,i*4)>=0 && I32(plc,i*4)<=I32(plc,(i+1)*4),"Invalid DOC section order.");
                int sep=I32(plc,records+i*12+2);
                if(sep==-1)continue; // default section properties
                int length=U16(word,sep);
                int pos=sep+2;
                Require(length<=4096 && pos<=word.Length-length,"Invalid DOC section properties length.");
                int end=pos+length;
                while(pos<end){
                    Require(pos<=end-2,"Truncated section modifier.");
                    int code=U16(word,pos);
                    pos+=2;
                    int size=SprmOperandSize(word,pos,end,code);
                    string key=null,value=null;
                    switch(code){
                        case 0xb021:key="pgMar.left";break;
                        case 0xb022:key="pgMar.right";break;
                        case 0x9023:key="pgMar.top";break;
                        case 0x9024:key="pgMar.bottom";break;
                        case 0xb01f:key="pgSz.w";break;
                        case 0xb020:key="pgSz.h";break;
                        case 0x301d:key="pgSz.orient";value=word[pos]==1?"landscape":"portrait";break;
                        case 0x500b:key="cols.num";value=(U16(word,pos)+1).ToString(System.Globalization.CultureInfo.InvariantCulture);break;
                        case 0x900c:key="cols.space";break;
                    }
                    if(key!=null){
                        if(value==null)value=unchecked((short)U16(word,pos)).ToString(System.Globalization.CultureInfo.InvariantCulture);
                        output["Corpo / secao "+(i+1)+" / "+key]=value;
                    }
                    pos+=size;
                }
            }
        }
        private static void ReadShapeAnchors(byte[] plc,string area,bool header,Dictionary<string,string> output,AnchoredPictures pictures,
            Dictionary<string,string> previews,CancellationToken token){
            if(plc.Length==0)return;
            const int recordSize=26;
            const int entrySize=4+recordSize;
            Require(plc.Length>=4 && (plc.Length-4)%entrySize==0 && plc.Length<=4+entrySize*12000,"Invalid DOC shape table.");
            int count=(plc.Length-4)/entrySize,records=(count+1)*4;
            for(int i=0;i<count;i++){
                token.ThrowIfCancellationRequested();
                Require(I32(plc,i*4)>=0 && I32(plc,i*4)<=I32(plc,(i+1)*4),"Invalid DOC shape anchor order.");
            }
            var seen=new HashSet<int>();
            for(int i=0;i<count;i++){
                token.ThrowIfCancellationRequested();
                int record=records+i*recordSize;
                int shapeId=I32(plc,record);
                Require(header || shapeId<=0 || seen.Add(shapeId),"Duplicate shape anchor in DOC region.");
                int x=I32(plc,record+4),y=I32(plc,record+8);
                long width=(long)I32(plc,record+12)-x,height=(long)I32(plc,record+16)-y;
                int flags=U16(plc,record+20);
                // Compare observed bounds and positioning flags independently of internal shape IDs.
                string location=area+" / Forma "+(i+1);
                string key=location+" / Posicao e dimensoes";
                if(pictures!=null)pictures.GroupEvidence(shapeId,new WordRectangle(x,y,width,height),location,output,previews);
                var picture=pictures==null?null:pictures.Find(shapeId);
                if(picture!=null){
                    string imageKey=location+" / Imagem";
                    output[imageKey]=picture.Evidence;
                    if(picture.Preview!=null){previews[imageKey]=picture.Preview;previews[key]=picture.Preview;}
                }
                output[key]=String.Format(System.Globalization.CultureInfo.InvariantCulture,
                    "X: {0}; Y: {1}; largura: {2}; altura: {3} twips; referencia horizontal: {4}; referencia vertical: {5}; quebra: {6}{7}",
                    x,y,width,height,(flags>>1)&3,(flags>>3)&3,(flags>>5)&15,(flags&0x4000)!=0?"; atras do texto":"");
            }
        }
        private static int SprmOperandSize(byte[] data,int pos,int end,int code){
            int size;
            switch(code>>13){
                case 0:case 1:size=1;break;
                case 2:case 4:case 5:size=2;break;
                case 3:size=4;break;
                case 7:size=3;break;
                default:
                    Require(pos<end,"Truncated variable Word modifier.");
                    size=1+data[pos];break;
            }
            Require(pos<=end-size,"Truncated Word modifier operand.");
            return size;
        }
        private static void ReadSummary(byte[] data,Dictionary<string,string> result){
            Require(U16(data,0)==0xfffe && I32(data,24)>=1,"Invalid DOC property set.");
            int section=I32(data,44);
            Require(section>=48 && section<=data.Length-8,"Invalid DOC property set offset.");
            int size=I32(data,section),count=I32(data,section+4);
            Require(size>=8 && size<=data.Length-section && count>=0 && count<=Math.Min(256,(size-8)/8),"Invalid DOC property table.");
            int codePage=1252;
            for(int i=0;i<count;i++){
                int slot=section+8+i*8;
                if(I32(data,slot)!=1)continue;
                int relative=I32(data,slot+4);
                Require(relative>=8+8*count && relative<=size-8,"Invalid DOC code page property.");
                if(I32(data,section+relative)==2)codePage=U16(data,section+relative+4);
            }
            for(int i=0;i<count;i++){
                int slot=section+8+i*8,relative=I32(data,slot+4);
                Require(relative>=8+8*count && relative<=size-8,"Invalid DOC property offset.");
                string label=null;
                switch(I32(data,slot)){
                    case 2:label="Titulo";break;
                    case 3:label="Assunto";break;
                    case 4:label="Autor";break;
                    case 5:label="Palavras-chave";break;
                    case 6:label="Descricao";break;
                    case 8:label="Ultimo autor";break;
                    case 9:label="Numero da revisao";break;
                    case 12:label="Criacao";break;
                    case 13:label="Ultimo salvamento";break;
                }
                if(label==null)continue;
                int pos=section+relative;
                int type=I32(data,pos);
                string value=null;
                if(type==30 || type==31){
                    int chars=I32(data,pos+4);
                    int width=type==31?2:1;
                    Require(chars>0 && chars<=16384 && chars<=(size-relative-8)/width,"Invalid DOC string property length.");
                    if(type==31)value=new UnicodeEncoding(false,false,true).GetString(data,pos+8,checked(chars*2)).TrimEnd('\0');
                    else{
                        Require(codePage==1252 || codePage==28591 || codePage==65001,"Unsupported DOC summary code page.");
                        if(codePage==65001)value=new UTF8Encoding(false,true).GetString(data,pos+8,chars).TrimEnd('\0');
                        else{
                            var text=new StringBuilder(chars);
                            for(int j=0;j<chars && data[pos+8+j]!=0;j++){
                                byte ch=data[pos+8+j];
                                text.Append(codePage==1252 && ch>=0x80 && ch<=0x9f?CompressedMap[ch-0x80]:(char)ch);
                            }
                            value=text.ToString();
                        }
                    }
                }else if(type==64){
                    Require(relative<=size-12,"Invalid DOC FILETIME property.");
                    long ticks=(uint)I32(data,pos+4)|((long)(uint)I32(data,pos+8)<<32);
                    if(ticks>=0 && ticks<=DateTime.MaxValue.ToFileTimeUtc())
                        value=DateTime.FromFileTimeUtc(ticks).ToString("o",System.Globalization.CultureInfo.InvariantCulture);
                }
                if(value!=null){Require(!result.ContainsKey(label),"Duplicate DOC administrative property.");result.Add(label,value);}
            }
        }
        private static string VisibleText(string text,CancellationToken token) {
            var visible=new StringBuilder(text.Length);
            var fields=new Stack<bool>();
            int hidden=0;
            for(int i=0;i<text.Length;i++) {
                if((i&4095)==0)token.ThrowIfCancellationRequested();
                char ch=text[i];
                if(ch==0x13){fields.Push(false);hidden++;continue;}
                if(ch==0x14 && fields.Count>0){if(!fields.Pop())hidden--;fields.Push(true);continue;}
                if(ch==0x15 && fields.Count>0){if(!fields.Pop())hidden--;continue;}
                if(hidden>0)continue;
                if(ch=='\r' || ch==0x07)visible.Append('\n');
                else if(ch=='\t' || ch>=0x20)visible.Append(ch);
                else if(ch==0x0b)visible.Append('\u2028');
            }
            return new UTF8Encoding(false,true).GetString(new UTF8Encoding(false,true).GetBytes(visible.ToString()));
        }
    }
}
