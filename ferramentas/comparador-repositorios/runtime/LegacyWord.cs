// Bounded text projection for the Word 97–2007 binary document piece table.
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
using System.Threading;

namespace CentralBC.Comparator {
    public static class LegacyWord {
        private static void Require(bool valid,string reason) {
            if(!valid)throw new InvalidDataException(reason);
        }
        private static int U16(byte[] data,int offset) {
            Require(offset>=0 && offset<=data.Length-2,"Truncated Word binary field.");
            return data[offset]|(data[offset+1]<<8);
        }
        private static int I32(byte[] data,int offset) {
            return U16(data,offset)|(U16(data,offset+2)<<16);
        }
        public static string MainText(byte[] bytes,int maxBytes,CancellationToken token) {
            var word=LegacyWorkbook.ReadCompoundStream(bytes,maxBytes,token,"WordDocument");
            var version=U16(word,2);
            Require(U16(word,0)==0xa5ec && version>=0x00c1 && version<=0x0112,"Unsupported Word binary generation.");
            var flags=U16(word,10);
            Require((flags&0x8100)==0,"Encrypted or obfuscated DOC.");
            var longs=checked(34+2*U16(word,32));
            Require(U16(word,longs)>=11,"Incomplete Word FIB long fields.");
            var textCount=I32(word,longs+2+3*4);
            Require(textCount>=0 && textCount<=2*1024*1024,"DOC body character budget exceeded.");
            var pairs=checked(longs+2+4*U16(word,longs));
            Require(U16(word,pairs)>33,"Missing Word piece table reference.");
            var offset=I32(word,pairs+2+33*8);
            var size=I32(word,pairs+2+33*8+4);
            var table=LegacyWorkbook.ReadCompoundStream(bytes,maxBytes,token,(flags&0x0200)!=0?"1Table":"0Table");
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
            const string compressedMap="\u20ac\u0081\u201a\u0192\u201e\u2026\u2020\u2021\u02c6\u2030\u0160\u2039\u0152\u008d\u017d\u008f\u0090\u2018\u2019\u201c\u201d\u2022\u2013\u2014\u02dc\u2122\u0161\u203a\u0153\u009d\u017e\u0178";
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
                Require(physical<=word.Length-count*(compressed?1:2),"DOC piece outside document stream.");
                if(compressed) {
                    for(int j=0;j<count;j++){
                        byte ch=word[physical+j];text.Append(ch>=0x80&&ch<=0x9f?compressedMap[ch-0x80]:(char)ch);
                    }
                } else {
                    for(int j=0;j<count;j++)text.Append((char)U16(word,physical+j*2));
                }
            }
            Require(text.Length==textCount,"DOC main story only partially captured.");
            var visible=new StringBuilder(text.Length);
            var fields=new Stack<bool>();
            int hidden=0;
            foreach(char ch in text.ToString()) {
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
