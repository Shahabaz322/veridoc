@@ .. @@
   },
   {
-    accessorKey: "documents.creator_address",
+    accessorKey: "documents.owner_address",
     header: "Sender",
   },
@@ .. @@
                 <div className="mb-2 text-sm text-muted-foreground">
                   <span className="font-medium">Sender:</span>{" "}
-                  {req.documents.creator_address}
+                  {req.documents.owner_address}
                 </div>