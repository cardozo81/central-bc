using System;
using System.Globalization;

namespace CentralBC.Comparator {
    public sealed class WordListCounter {
        private readonly long?[] positions=new long?[9];

        // A restart of -1 disables reset. Other values are zero-based ancestor levels.
        public string Advance(int level,int[] starts,int[] restarts,string[] formats,string pattern){
            positions[level]=positions[level].HasValue?positions[level].Value+1:starts[level];
            for(int i=level+1;i<positions.Length;i++)
                if(restarts[i]>=level)positions[i]=null;
            for(int i=0;i<=level;i++){
                string placeholder="%"+(i+1).ToString(CultureInfo.InvariantCulture);
                if(pattern.Contains(placeholder))pattern=pattern.Replace(placeholder,Format(positions[i]??starts[i],formats[i]));
            }
            return pattern;
        }

        private static string Format(long value,string format){
            if(format=="decimalZero")return value.ToString("D2",CultureInfo.InvariantCulture);
            if(value>0 && value<=3999 && (format=="upperRoman" || format=="lowerRoman")){
                int[] numbers={1000,900,500,400,100,90,50,40,10,9,5,4,1};
                string[] letters={"M","CM","D","CD","C","XC","L","XL","X","IX","V","IV","I"};
                var output=new System.Text.StringBuilder();
                for(int i=0;i<numbers.Length;i++){
                    while(value>=numbers[i]){output.Append(letters[i]);value-=numbers[i];}
                }
                return format=="lowerRoman"?output.ToString().ToLowerInvariant():output.ToString();
            }
            if(value>0 && value<=702 && (format=="upperLetter" || format=="lowerLetter")){
                char letter=(char)((format=="upperLetter"?'A':'a')+(value-1)%26);
                return new string(letter,(int)((value-1)/26)+1);
            }
            return value.ToString(CultureInfo.InvariantCulture);
        }
    }
}
