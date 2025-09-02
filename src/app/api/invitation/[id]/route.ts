@@ .. @@
 export async function PUT(req: NextRequest, { params }: { params: { id: string } }) {
-  const invitationId = Number(params.id);
-  if (isNaN(invitationId)) {
-    return NextResponse.json({ error: 'Incorrect id' }, { status: 400 });
-  }
+  const invitationId = params.id; // Keep as string for UUID
 
   const { status, public_key, encrypted_aes_key } = await req.json();
   
   if (!status) {
     return NextResponse.json({ error: 'Status is required' }, { status: 400 });
   }
 
   const updated = await orm.updateInvitationStatus(
-    invitationId,
+    parseInt(invitationId), // Convert to number if needed by ORM
     status,
     { public_key, encrypted_aes_key }
   );
   
   if (!updated) {
     return NextResponse.json({ error: 'Error updating invitation' }, { status: 500 });
   }
   
   return NextResponse.json(updated);
 }