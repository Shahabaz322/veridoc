@@ .. @@
 const columns: ColumnDef<Document>[] = [
   {
     accessorKey: "title",
     header: "Name",
     cell: ({ row }) => (
       <span className="text-primary">{row.original.title}</span>
     ),
   },
   {
-    // FIXED: Changed from 'creator_address' to 'owner_address' to match database schema
     accessorKey: "owner_address",
     header: "Owner Address",
   },
@@ .. @@
         }
         const data: Document[] = await response.json();
         
-        // FIXED: Changed from 'creator_address' to 'owner_address' to match database schema
         const userCreatedDocs = data.filter(
           (doc) => doc.owner_address.toLowerCase() === account.toLowerCase()
         );