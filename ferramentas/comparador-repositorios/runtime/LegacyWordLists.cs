using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;
using System.Threading;

namespace CentralBC.Comparator {
    public static partial class LegacyWord {
        private const string ListInstanceKey="\0ilfo";
        private const string ListLevelKey="\0ilvl";

        private sealed class LegacyListLevel {
            public int Start,Restart,Alignment,Suffix;
            public string Format,Pattern;
            public SortedDictionary<string,string> Paragraph,Marker;
        }

        private sealed class LegacyList {
            public readonly LegacyListLevel[] Levels;
            public readonly int[] Starts=new int[9],Restarts=new int[9];
            public readonly string[] Formats=new string[9];
            public WordListCounter Counter=new WordListCounter();

            public LegacyList(LegacyListLevel[] levels){
                Levels=(LegacyListLevel[])levels.Clone();
                for(int i=0;i<levels.Length;i++){
                    if(levels[i]==null)continue;
                    Starts[i]=levels[i].Start;Restarts[i]=levels[i].Restart;Formats[i]=levels[i].Format;
                }
            }

            public string Advance(int level){
                var definition=Levels[level];
                string label=Counter.Advance(level,Starts,Restarts,Formats,definition.Pattern);
                string suffix=definition.Suffix==0?"tab":definition.Suffix==1?"space":definition.Suffix==2?"nothing":"indefinido";
                string alignment=definition.Alignment==0?"left":definition.Alignment==1?"center":definition.Alignment==2?"right":"indefinido";
                return String.Format(CultureInfo.InvariantCulture,"Nível {0} · {1} · {2} · separador {3} · alinhamento {4}",
                    level+1,definition.Format,label,suffix,alignment);
            }
        }

        private static LegacyList[] ReadLegacyLists(byte[] word,byte[] table,int pairs,CancellationToken token){
            const int listPair=73,overridePair=74;
            byte[] overrides=ReadFibTable(word,table,pairs,overridePair);
            if(overrides.Length==0)return new LegacyList[0];
            Require(U16(word,pairs)>listPair,"DOC list templates missing.");
            int offset=I32(word,pairs+2+listPair*8),size=I32(word,pairs+6+listPair*8);
            Require(size>=2 && offset>=0 && offset<=table.Length-size,"Invalid DOC list template table.");
            int count=U16(table,offset),headers=offset+2;
            Require(count<=4096 && size>=2+28*count,"Invalid DOC list template count.");
            int levelPosition=headers+28*count;
            // The FIB length can cover only LSTF records. LVLs immediately follow them.
            int limit=(int)Math.Min(table.Length,(long)offset+2*1024*1024);
            var templates=new Dictionary<int,LegacyListLevel[]>();
            for(int i=0;i<count;i++){
                token.ThrowIfCancellationRequested();
                int record=headers+28*i,key=I32(table,record);
                Require(!templates.ContainsKey(key),"Duplicate DOC list template.");
                var entries=new LegacyListLevel[9];
                int levels=(table[record+26]&1)!=0?1:9;
                for(int level=0;level<levels;level++)entries[level]=ReadLegacyListLevel(table,ref levelPosition,limit,level);
                templates.Add(key,entries);
            }

            int instances=I32(overrides,0);
            Require(instances>=0 && instances<=8192 && instances<=(overrides.Length-4)/16,"Invalid DOC list instance count.");
            int body=4+16*instances;
            var result=new LegacyList[instances+1];
            for(int i=0;i<instances;i++){
                token.ThrowIfCancellationRequested();
                int record=4+16*i,changes=overrides[record+12];
                Require(changes<=9 && body<=overrides.Length-4,"Invalid DOC list override record.");
                body+=4; // LFOData.lcp
                LegacyListLevel[] template;
                Require(templates.TryGetValue(I32(overrides,record),out template),"DOC list override points to a missing template.");
                var levels=(LegacyListLevel[])template.Clone();
                var starts=new Dictionary<int,int>();
                var seen=new HashSet<int>();
                for(int j=0;j<changes;j++){
                    Require(body<=overrides.Length-8,"Truncated DOC list override.");
                    int start=I32(overrides,body),flags=I32(overrides,body+4),level=flags&15;
                    body+=8;
                    Require(level<9 && seen.Add(level),"Invalid or duplicate DOC list level override.");
                    if((flags&32)!=0)levels[level]=ReadLegacyListLevel(overrides,ref body,overrides.Length,level);
                    if((flags&16)!=0)starts.Add(level,start);
                }
                var instance=new LegacyList(levels);
                foreach(var start in starts)instance.Starts[start.Key]=start.Value;
                result[i+1]=instance;
            }
            return result;
        }

        private static LegacyListLevel ReadLegacyListLevel(byte[] data,ref int offset,int limit,int level){
            Require(offset>=0 && offset<=limit-28,"Truncated DOC list level.");
            int para=data[offset+25],character=data[offset+24],p=offset+28,c=p+para,end=c+character;
            Require(end<=limit-2,"Truncated DOC list level formatting.");
            int length=U16(data,end);end+=2;
            Require(length<=255 && end<=limit-2*length,"Invalid DOC list marker.");
            string raw=Encoding.Unicode.GetString(data,end,2*length);
            var pattern=new StringBuilder(raw.Length);
            foreach(char ch in raw){
                if(ch<9)pattern.Append('%').Append((int)ch+1);
                else pattern.Append(ch);
            }
            int format=data[offset+4];
            string[] common={"decimal","upperRoman","lowerRoman","upperLetter","lowerLetter"};
            int restart=(data[offset+5]&8)==0?level-1:
                (data[offset+26]<level?data[offset+26]:-1);
            var entry=new LegacyListLevel{
                Start=I32(data,offset),Restart=restart,Format=format<common.Length?common[format]:format==23?"bullet":format==255?"none":"formato "+format,
                Pattern=pattern.ToString(),Alignment=data[offset+5]&3,Suffix=data[offset+15],
                Paragraph=DecodeFormatting(data,p,c).Properties,Marker=DecodeFormatting(data,c,c+character).Properties
            };
            entry.Paragraph.Remove(ListInstanceKey);entry.Paragraph.Remove(ListLevelKey);
            offset=end+2*length;
            return entry;
        }
    }
}
