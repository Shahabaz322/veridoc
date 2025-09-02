@@ .. @@
         <div>
           <label className="block mb-1 font-medium">Creator Address</label>
           <div className="flex items-center gap-2">
-            <Input type="text" value={document.creator_address} readOnly />
+            <Input type="text" value={document.owner_address} readOnly />
             {account &&
-              document.creator_address.toLowerCase() ===
+              document.owner_address.toLowerCase() ===
                 account.toLowerCase() && (
                 <span className="text-xs text-gray-500">(You)</span>
               )}
@@ .. @@
   // Combine creator and invited signers, ensure uniqueness
   const allSigners = new Set<string>();
-  if (document.creator_address) {
-    allSigners.add(document.creator_address.toLowerCase());
+  if (document.owner_address) {
+    allSigners.add(document.owner_address.toLowerCase());
   }
   invitations.forEach((inv) =>
     allSigners.add(inv.wallet_address.toLowerCase())