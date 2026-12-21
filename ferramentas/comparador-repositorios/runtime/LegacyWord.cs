// Bounded text projection for the Word 97–2007 binary document piece table.
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
using System.Threading;

namespace CentralBC.Comparator {
    public sealed class LegacyWordStory {
        public string Label {get;internal set;}
        public string Text {get;internal set;}
        public bool Administrative {get;internal set;}
        public LegacyWordParagraph[] Paragraphs {get;internal set;}
    }
    public sealed class LegacyWordParagraph {
        public string Text {get;internal set;}
        public string Format {get;internal set;}
        public LegacyWordRun[] Runs {get;internal set;}
        public string Objects {get;internal set;}
        public string Preview {get;internal set;}
    }
    public sealed class LegacyWordRun {
        public int Start {get;internal set;}
        public int Length {get;internal set;}
        public string Format {get;internal set;}
    }
    public sealed class LegacyWordObservation {
        public LegacyWordStory[] Stories {get;internal set;}
        public Dictionary<string,string> Sections {get;internal set;}
        public Dictionary<string,string> Metadata {get;internal set;}
        public string[] Diagnostics {get;internal set;}
    }
    public static class LegacyWord {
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
            public bool Deleted,Inserted,NonPictureObject;
            public int PictureOffset=-1;
        }
        private sealed class InlinePicture {
            public string Evidence,Preview;
        }
        private sealed class InlinePictures {
            private readonly byte[] data;
            private readonly CancellationToken token;
            private readonly Dictionary<int,InlinePicture> cache=new Dictionary<int,InlinePicture>();
            private int occurrences,contentBudget=16*1024*1024,previewBudget=1024*1024;
            public bool Incomplete {get;private set;}
            public InlinePictures(byte[] data,CancellationToken token){this.data=data;this.token=token;}
            public InlinePicture Find(int offset){
                if(++occurrences>12000){Incomplete=true;return null;}
                InlinePicture picture;
                if(cache.TryGetValue(offset,out picture))return picture;
                try{picture=Read(offset);}
                catch(InvalidDataException){picture=null;}
                if(picture==null)Incomplete=true;
                cache.Add(offset,picture);
                return picture;
            }
            private int RecordEnd(int start,int limit){
                Require(start>=0 && start<=limit-8,"Truncated DOC picture record.");
                int size=I32(data,start+4);
                Require(size>=0 && size<=limit-start-8,"Invalid DOC picture record size.");
                return start+8+size;
            }
            private InlinePicture Read(int start){
                const int descriptorSize=68;
                token.ThrowIfCancellationRequested();
                Require(data!=null && start>=0 && start<=data.Length-descriptorSize,"DOC picture storage unavailable.");
                int length=I32(data,start),header=U16(data,start+4),mode=U16(data,start+6);
                Require(header>=descriptorSize && length>header && length<=data.Length-start,"Invalid DOC picture descriptor.");
                // External picture names and OLE data are deliberately not resolved.
                if(mode!=0x64)return null;
                int end=start+length,shape=start+header;
                int record=RecordEnd(shape,end);
                Require(U16(data,shape+2)==0xf004,"DOC inline picture shape is missing.");
                if(record==end)return null;
                int recordEnd=RecordEnd(record,end);
                if(U16(data,record+2)==0xf007){
                    const int storeHeader=36;
                    int store=record+8;
                    Require(recordEnd-store>=storeHeader,"Truncated DOC picture store entry.");
                    record=store+storeHeader+data[store+33];
                    recordEnd=RecordEnd(record,recordEnd);
                }
                int type=U16(data,record+2);
                if(type!=0xf01e && type!=0xf01d && type!=0xf02a)return null;
                string format=type==0xf01e?"PNG":"JPEG";
                for(int tags=17;tags<=33;tags+=16){
                    int content=record+8+tags,contentLength=recordEnd-content;
                    if(contentLength<8 || contentLength>contentBudget)continue;
                    bool signature=type==0xf01e?
                        data[content]==137&&data[content+1]==80&&data[content+2]==78&&data[content+3]==71&&
                        data[content+4]==13&&data[content+5]==10&&data[content+6]==26&&data[content+7]==10:
                        data[content]==255&&data[content+1]==216&&data[content+2]==255;
                    if(!signature)continue;
                    var bytes=new byte[contentLength];
                    Buffer.BlockCopy(data,content,bytes,0,contentLength);
                    contentBudget-=contentLength;
                    var picture=new InlinePicture{Evidence=String.Format(System.Globalization.CultureInfo.InvariantCulture,
                        "Imagem {0} SHA-256: {1}; largura: {2}; altura: {3} twips; escala: {4} / {5} milésimos",format,ZipIntegrity.Sha256(bytes),
                        U16(data,start+28),U16(data,start+30),U16(data,start+32),U16(data,start+34))};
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
            List<FormatSpan> characterSpans=new List<FormatSpan>(),paragraphSpans=new List<FormatSpan>();
            try{characterSpans=ReadFormatting(word,ReadFibTable(word,table,pairs,12),layout,false,token);}
            catch(InvalidDataException){diagnostics.Add("DOC: formatacao de caracteres parcialmente interpretada.");}
            try{paragraphSpans=ReadFormatting(word,ReadFibTable(word,table,pairs,13),layout,true,token);}
            catch(InvalidDataException){diagnostics.Add("DOC: formatacao de paragrafos parcialmente interpretada.");}
            byte[] data=null;
            if(characterSpans.Exists(span=>span.PictureOffset>=0 && !span.NonPictureObject)){
                try{data=compound.TryReadStream("Data");}
                catch(InvalidDataException){diagnostics.Add("DOC: stream de imagens indisponivel.");}
            }
            var pictures=new InlinePictures(data,token);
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
                byte[] boundaries=empty;
                if(indexes[index]>=0){
                    try{boundaries=ReadFibTable(word,table,pairs,indexes[index]);}
                    catch(InvalidDataException){diagnostics.Add("DOC: indice indisponivel para "+labels[index]+".");}
                }
                // PlcffndTxt, PlcfandTxt, PlcfendTxt and PlcfHdd are arrays
                // of CPs relative to the start of their respective story.
                if(IsStoryBoundaryTable(boundaries,length,index==2)){
                    int count=boundaries.Length/4-1;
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
                        AddStory(stories,label,story.Substring(first,last-first),index==4,start+first,characterSpans,paragraphSpans,pictures,token);
                    }
                }else{
                    if(indexes[index]>=0)diagnostics.Add("DOC: regioes agrupadas, sem indice individual de "+labels[index]+".");
                    AddStory(stories,labels[index],story,index==4,start,characterSpans,paragraphSpans,pictures,token);
                }
            }
            if(pictures.Incomplete)diagnostics.Add("DOC: uma ou mais imagens inline indisponiveis ou em formato nao suportado.");
            try{ReadSections(word,ReadFibTable(word,table,pairs,6),sections,token);}
            catch(InvalidDataException){diagnostics.Add("DOC: limites ou propriedades da secao invalidos.");}
            foreach(int section in new int[]{40,41}){
                string area=section==40?"Corpo":"Cabecalhos e rodapes";
                try{ReadShapeAnchors(ReadFibTable(word,table,pairs,section),area,sections,token);}
                catch(InvalidDataException){diagnostics.Add("DOC: ancoras de formas invalidas em "+area+".");}
            }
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
            return new LegacyWordObservation{Stories=stories.ToArray(),Sections=sections,Metadata=metadata,Diagnostics=diagnostics.ToArray()};
        }
        private static void AddStory(List<LegacyWordStory> stories,string label,string value,bool administrative,int start,
            List<FormatSpan> characters,List<FormatSpan> paragraphs,InlinePictures pictures,CancellationToken token){
            Require(stories.Count<12000,"DOC story count exceeds budget.");
            if(administrative){
                stories.Add(new LegacyWordStory{Label=label,Text=VisibleText(value,token),Administrative=true,Paragraphs=new LegacyWordParagraph[0]});
                return;
            }
            var result=ProjectParagraphs(value,start,characters,paragraphs,pictures,token);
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
        private static LegacyWordParagraph[] ProjectParagraphs(string source,int firstCp,List<FormatSpan> characters,List<FormatSpan> paragraphs,InlinePictures pictures,CancellationToken token){
            int charIndex=FirstSpan(characters,firstCp),paraIndex=FirstSpan(paragraphs,firstCp);
            var result=new List<LegacyWordParagraph>();
            var text=new StringBuilder();
            var runs=new List<LegacyWordRun>();
            var fields=new Stack<FieldProjection>();
            var objects=new List<string>();
            int hidden=0;
            string paragraphFormat="",preview=null;
            for(int i=0;i<source.Length;i++){
                if((i&4095)==0)token.ThrowIfCancellationRequested();
                int cp=firstCp+i;
                while(charIndex<characters.Count && characters[charIndex].End<=cp)charIndex++;
                while(paraIndex<paragraphs.Count && paragraphs[paraIndex].End<=cp)paraIndex++;
                var chp=charIndex<characters.Count && characters[charIndex].Start<=cp?characters[charIndex]:null;
                var pap=paraIndex<paragraphs.Count && paragraphs[paraIndex].Start<=cp?paragraphs[paraIndex]:null;
                if(pap!=null)paragraphFormat=pap.Format;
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
                    result.Add(new LegacyWordParagraph{Text=text.ToString(),Format=paragraphFormat,Runs=runs.ToArray(),Objects=String.Join("\n",objects.ToArray()),Preview=preview});
                    Require(result.Count<12000,"DOC paragraph budget exceeded.");
                    text.Length=0;runs.Clear();objects.Clear();paragraphFormat="";preview=null;
                    continue;
                }
                if(ch!='\t' && ch!=0x0b && ch<0x20)continue;
                string format=chp==null?"":chp.Format;
                if(runs.Count!=0 && runs[runs.Count-1].Format==format)runs[runs.Count-1].Length++;
                else runs.Add(new LegacyWordRun{Start=text.Length,Length=1,Format=format});
                text.Append(ch==0x0b?'\u2028':ch);
            }
            if(text.Length>0 || objects.Count>0 || result.Count==0)result.Add(new LegacyWordParagraph{Text=text.ToString(),Format=paragraphFormat,Runs=runs.ToArray(),Objects=String.Join("\n",objects.ToArray()),Preview=preview});
            return result.ToArray();
        }
        private static List<FormatSpan> ReadFormatting(byte[] word,byte[] plc,List<Piece> pieces,bool paragraph,CancellationToken token){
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
                    int length=word[pos++];
                    if(paragraph){
                        if(length==0){Require(pos<end,"Invalid DOC paragraph modifier.");length=word[pos++]*2;}
                        else length=length*2-1;
                        Require(length>=2 && pos<=end-length,"Invalid DOC paragraph style reference.");
                        pos+=2;length-=2; // inherited style not projected without stylesheet resolution
                    }
                    Require(pos<=end-length,"Invalid DOC formatting modifier length.");
                    FormatSpan info=DecodeFormatting(word,pos,pos+length);
                    if(info.Format.Length==0 && !info.Deleted && !info.Inserted && info.PictureOffset<0)continue;
                    foreach(var piece in pieces){
                        Require(++checkedPieces<=2000000,"DOC formatting projection budget exceeded.");
                        int first=Math.Max(piece.Fc,fcStart),last=Math.Min(piece.Fc+piece.Count*piece.Width,fcEnd);
                        if(first>=last)continue;
                        Require((first-piece.Fc)%piece.Width==0 && (last-piece.Fc)%piece.Width==0,"DOC format splits a character.");
                        spans.Add(new FormatSpan{
                            Start=piece.Cp+(first-piece.Fc)/piece.Width,End=piece.Cp+(last-piece.Fc)/piece.Width,
                            Format=info.Format,Deleted=info.Deleted,Inserted=info.Inserted,
                            PictureOffset=info.PictureOffset,NonPictureObject=info.NonPictureObject
                        });
                        Require(spans.Count<=60000,"DOC formatting run budget exceeded.");
                    }
                }
            }
            spans.Sort((left,right)=>left.Start.CompareTo(right.Start));
            for(int i=1;i<spans.Count;i++)Require(spans[i-1].End<=spans[i].Start,"Overlapping DOC formatting runs.");
            return spans;
        }
        private static FormatSpan DecodeFormatting(byte[] word,int pos,int end){
            var result=new FormatSpan();
            var values=new SortedDictionary<string,string>(StringComparer.Ordinal);
            while(pos<end){
                Require(pos<=end-2,"Truncated DOC formatting opcode.");
                int code=U16(word,pos);
                pos+=2;
                // Table definitions have a two-byte length, unlike common variable modifiers.
                int size;
                if(code==0xd608 || code==0xd606){
                    Require(pos<=end-2,"Truncated DOC table modifier.");
                    size=checked(1+U16(word,pos));
                    Require(pos<=end-size,"Invalid DOC table modifier length.");
                }else size=SprmOperandSize(word,pos,end,code);
                switch(code){
                    case 0x0800:result.Deleted=word[pos]==1;break;
                    case 0x0801:result.Inserted=word[pos]==1;break;
                    case 0x6a03:result.PictureOffset=I32(word,pos);break;
                    case 0x0806:case 0x080a:case 0x0856:result.NonPictureObject|=word[pos]==1;break;
                    case 0x0835:if(word[pos]<2)values["Negrito"]=word[pos]==1?"sim":"nao";break;
                    case 0x0836:if(word[pos]<2)values["Italico"]=word[pos]==1?"sim":"nao";break;
                    case 0x2a3e:values["Sublinhado"]=word[pos].ToString();break;
                    case 0x6870:
                        if(word[pos+3]==0)values["Cor"]="#"+word[pos].ToString("X2")+word[pos+1].ToString("X2")+word[pos+2].ToString("X2");
                        break;
                    case 0x4a43:values["Tamanho da fonte"]=(U16(word,pos)/2.0).ToString(System.Globalization.CultureInfo.InvariantCulture)+" pt";break;
                    case 0x2403:case 0x2461:values["Alinhamento"]=word[pos].ToString();break;
                    case 0x2416:values["Em tabela"]=word[pos]==0?"nao":"sim";break;
                    case 0xa413:values["Espaco antes"]=U16(word,pos)+" twips";break;
                    case 0xa414:values["Espaco depois"]=U16(word,pos)+" twips";break;
                }
                pos+=size;
            }
            var formatted=new List<string>();
            foreach(var value in values)formatted.Add(value.Key+": "+value.Value);
            result.Format=String.Join("\n",formatted.ToArray());
            return result;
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
        private static void ReadShapeAnchors(byte[] plc,string area,Dictionary<string,string> output,CancellationToken token){
            if(plc.Length==0)return;
            const int recordSize=26;
            const int entrySize=4+recordSize;
            Require(plc.Length>=4 && (plc.Length-4)%entrySize==0 && plc.Length<=4+entrySize*12000,"Invalid DOC shape table.");
            int count=(plc.Length-4)/entrySize,records=(count+1)*4;
            for(int i=0;i<count;i++){
                token.ThrowIfCancellationRequested();
                Require(I32(plc,i*4)>=0 && I32(plc,i*4)<=I32(plc,(i+1)*4),"Invalid DOC shape anchor order.");
            }
            for(int i=0;i<count;i++){
                token.ThrowIfCancellationRequested();
                int record=records+i*recordSize;
                int x=I32(plc,record+4),y=I32(plc,record+8);
                long width=(long)I32(plc,record+12)-x,height=(long)I32(plc,record+16)-y;
                int flags=U16(plc,record+20);
                // Compare observed bounds and positioning flags independently of internal shape IDs.
                string key=area+" / Forma "+(i+1)+" / Posicao e dimensoes";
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
