@@ .. @@
 export async function GET(req: NextRequest) {
   const wallet = req.nextUrl.searchParams.get('wallet');
   const walletAddress = req.nextUrl.searchParams.get('wallet_address');
   const docId = req.nextUrl.searchParams.get('document_id');
   
   if (docId && (wallet || walletAddress)) {
     const address = wallet || walletAddress;
-    const invitations = await orm.getInvitationsByDocumentId(Number(docId));
-    const specificInvitation = invitations.find(inv => inv.wallet_address.toLowerCase() === address!.toLowerCase());
+    const invitations = await orm.getInvitationsByDocumentId(docId);
+    const specificInvitation = invitations.find(inv => inv.wallet_address.toLowerCase() === address!.toLowerCase());
     if (!specificInvitation) {
       return NextResponse.json({ error: 'No invitation found' }, { status: 404 });
     }
     return NextResponse.json(specificInvitation);
   }
   
   if (wallet || walletAddress) {
     const address = wallet || walletAddress;
-    const data = await orm.getInvitationsByWalletAddress(address!);
+    const data = await orm.getInvitationsWithDocumentsByWalletAddress(address!);
     return NextResponse.json(data);
   }
   if (docId) {
-    const data = await orm.getInvitationsByDocumentId(Number(docId));
+    const data = await orm.getInvitationsByDocumentId(docId);
     return NextResponse.json(data);
   }
   return NextResponse.json({ error: 'Not specified wallet/wallet_address or document_id' }, { status: 400 });
 }