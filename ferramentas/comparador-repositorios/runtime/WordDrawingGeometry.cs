using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Threading;
using System.Xml;

namespace CentralBC.Comparator {
    internal struct WordRectangle {
        public readonly double X,Y,Width,Height;
        public WordRectangle(double x,double y,double width,double height){
            X=x;Y=y;Width=width;Height=height;
        }
    }

    internal struct WordAffine {
        private readonly double a,b,c,d,x,y;
        private WordAffine(double a,double b,double c,double d,double x,double y){
            this.a=a;this.b=b;this.c=c;this.d=d;this.x=x;this.y=y;
        }
        public WordAffine Then(WordAffine parent){
            return new WordAffine(
                parent.a*a+parent.c*b,parent.b*a+parent.d*b,
                parent.a*c+parent.c*d,parent.b*c+parent.d*d,
                parent.a*x+parent.c*y+parent.x,parent.b*x+parent.d*y+parent.y);
        }
        public static WordAffine Map(WordRectangle source,WordRectangle destination,double rotation,bool flipH,bool flipV){
            if(source.Width<=0 || source.Height<=0 || destination.Width<0 || destination.Height<0)
                throw new InvalidDataException("Dimensões de transformação inválidas.");
            double sx=destination.Width/source.Width*(flipH?-1:1),sy=destination.Height/source.Height*(flipV?-1:1);
            double radians=rotation*Math.PI/180,cos=Math.Cos(radians),sin=Math.Sin(radians);
            double a=cos*sx,b=sin*sx,c=-sin*sy,d=cos*sy;
            double centerX=source.X+source.Width/2,centerY=source.Y+source.Height/2;
            return new WordAffine(a,b,c,d,
                destination.X+destination.Width/2-a*centerX-c*centerY,
                destination.Y+destination.Height/2-b*centerX-d*centerY);
        }
        private static string Coordinate(double value){
            if(Double.IsInfinity(value)||Double.IsNaN(value)||Math.Abs(value)>1e15)
                throw new InvalidDataException("Coordenada efetiva fora do limite.");
            return (Math.Abs(value)<0.0000005?0:value).ToString("0.######",CultureInfo.InvariantCulture);
        }
        private string Point(int px,int py){return Coordinate(a*px+c*py+x)+", "+Coordinate(b*px+d*py+y);}
        public string Corners(){return Point(0,0)+" → "+Point(1,0)+" → "+Point(1,1)+" → "+Point(0,1);}
    }

    public static class WordDrawingGeometry {
        private const string Drawing="http://schemas.openxmlformats.org/drawingml/2006/main";
        private static readonly WordRectangle Unit=new WordRectangle(0,0,1,1);

        public static string[] Resolve(XmlElement drawing,CancellationToken token){
            var namespaces=new XmlNamespaceManager(drawing.OwnerDocument.NameTable);
            namespaces.AddNamespace("a",Drawing);
            var result=new List<string>();
            int count=0;
            foreach(XmlElement node in drawing.SelectNodes(".//a:xfrm",namespaces)){
                token.ThrowIfCancellationRequested();
                if(++count>2048)throw new InvalidDataException("Limite de transformações por desenho excedido.");
                var owner=node.ParentNode as XmlElement;
                if(owner==null || (owner.LocalName!="spPr" && owner.LocalName!="grpSpPr" && owner.LocalName!="xfrm"))continue;
                if(owner.LocalName=="grpSpPr")continue;
                var affine=Read(node,namespaces,false);
                XmlNode current=owner.ParentNode;
                int depth=0;
                while(current!=null && !Object.ReferenceEquals(current,drawing)){
                    if(++depth>64)throw new InvalidDataException("Limite de grupos aninhados excedido.");
                    var group=current.SelectSingleNode("*[local-name()='grpSpPr']/a:xfrm",namespaces) as XmlElement;
                    if(group!=null)affine=affine.Then(Read(group,namespaces,true));
                    current=current.ParentNode;
                }
                result.Add("Geometria efetiva "+(result.Count+1)+": "+affine.Corners()+" EMU");
            }
            return result.ToArray();
        }

        private static WordAffine Read(XmlElement node,XmlNamespaceManager namespaces,bool group){
            var origin=node.SelectSingleNode("a:off",namespaces) as XmlElement;
            var size=node.SelectSingleNode("a:ext",namespaces) as XmlElement;
            var child=node.SelectSingleNode("a:chOff",namespaces) as XmlElement;
            var childExtent=node.SelectSingleNode("a:chExt",namespaces) as XmlElement;
            if(size==null || !size.HasAttribute("cx") || !size.HasAttribute("cy") ||
                (group && (childExtent==null || !childExtent.HasAttribute("cx") || !childExtent.HasAttribute("cy"))))
                throw new InvalidDataException("Transformação sem extents verificáveis.");
            var destination=new WordRectangle(Number(origin,"x",0),Number(origin,"y",0),Number(size,"cx",0),Number(size,"cy",0));
            var source=group?new WordRectangle(Number(child,"x",0),Number(child,"y",0),
                Number(childExtent,"cx",destination.Width),Number(childExtent,"cy",destination.Height)):Unit;
            return WordAffine.Map(source,destination,Number(node,"rot",0)/60000,Boolean(node,"flipH"),Boolean(node,"flipV"));
        }
        private static bool Boolean(XmlElement node,string name){
            string value=node.GetAttribute(name);
            return value=="1" || value=="true" || value=="on";
        }
        private static double Number(XmlElement node,string name,double fallback){
            if(node==null || !node.HasAttribute(name))return fallback;
            long value;
            if(!Int64.TryParse(node.GetAttribute(name),NumberStyles.Integer,CultureInfo.InvariantCulture,out value) || Math.Abs((double)value)>1e12)
                throw new InvalidDataException("Coordenada de transformação DOCX inválida.");
            return value;
        }
    }
}
