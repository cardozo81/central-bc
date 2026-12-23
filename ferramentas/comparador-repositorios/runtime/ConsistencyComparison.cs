// Pure metadata observation comparison; not an atomic snapshot guarantee.
using System;
using System.Collections.Generic;
namespace CentralBC.Comparator {
    public sealed class InventoryRevalidation {
        public string Status { get; internal set; }
        public bool KnownCoverageStable { get; internal set; }
        public string[] ChangedPaths { get; internal set; }
        public string Diagnostic { get; internal set; }
    }
    public static class ConsistencyComparison {
        // Exact ordinal path comparison; no final absence/equality claim if either
        // inventory is partial. Metadata stability is observational, not atomic.
        public static InventoryRevalidation Revalidate(InventoryResult initial,InventoryResult final) {
            if(initial==null || final==null || !String.Equals(initial.Root,final.Root,StringComparison.Ordinal))
                throw new ArgumentException("Same inventory root required.");
            var previous=new Dictionary<string,InventoryEntry>(StringComparer.Ordinal);
            foreach(var entry in initial.Entries) previous.Add(entry.RelativePath,entry);
            var changed=new List<string>();
            if(!String.Equals(initial.RootIdentity,final.RootIdentity,StringComparison.Ordinal)) changed.Add("");
            foreach(var entry in final.Entries) {
                InventoryEntry before;
                if(!previous.TryGetValue(entry.RelativePath,out before) || !SameMetadata(before,entry))
                    changed.Add(entry.RelativePath);
                previous.Remove(entry.RelativePath);
            }
            foreach(string path in previous.Keys) changed.Add(path);
            changed.Sort(StringComparer.Ordinal);
            bool complete=initial.Status=="Observed" && final.Status=="Observed";
            return new InventoryRevalidation { Status=!complete?"Inconclusive":changed.Count>0?"Changed":"ObservedStable",
                KnownCoverageStable=!complete && changed.Count==0 && !String.IsNullOrEmpty(initial.RootIdentity) &&
                    SameAccessGaps(initial.Diagnostics,final.Diagnostics),
                ChangedPaths=changed.ToArray(),Diagnostic=!complete?"Incomplete initial or final inventory.":null };
        }
        // A persistent access gap can retain known evidence as a diagnostic only.
        private static bool SameAccessGaps(InventoryDiagnostic[] a,InventoryDiagnostic[] b) {
            if(a.Length==0 || a.Length!=b.Length)return false;
            var gaps=new HashSet<string>(StringComparer.Ordinal);
            foreach(var issue in a) {
                if(String.IsNullOrEmpty(issue.RelativePath) ||
                   !(issue.Message.StartsWith("SourceAccessDenied:",StringComparison.Ordinal) ||
                     issue.Message.StartsWith("SourceSharingViolation:",StringComparison.Ordinal)))return false;
                if(!gaps.Add(issue.RelativePath+"\0"+issue.Message))return false;
            }
            foreach(var issue in b) if(!gaps.Remove(issue.RelativePath+"\0"+issue.Message))return false;
            return gaps.Count==0;
        }
        public static bool SameMetadata(InventoryEntry a,InventoryEntry b) {
            return a!=null && b!=null && a.Kind==b.Kind && a.Size==b.Size && a.Attributes==b.Attributes &&
                a.LastWriteUtc==b.LastWriteUtc && a.CreationUtc==b.CreationUtc &&
                String.Equals(a.PhysicalIdentity,b.PhysicalIdentity,StringComparison.Ordinal) && a.LinkCount==b.LinkCount;
        }
    }
}
