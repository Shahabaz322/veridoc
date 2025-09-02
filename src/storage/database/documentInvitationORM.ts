@@ .. @@
   /**
    * Get all documents where user is either creator or invited as signer
    */
   async getDocumentsByWalletAddress(walletAddress: string): Promise<Document[]> {
   try {
-    // ✅ Get documents where user is the owner (not creator)
+    // Get documents where user is the owner
     const { data: ownedDocs, error: ownedError } = await this.supabase
       .from('documents')
       .select('*')
-      .eq('owner_address', walletAddress);  // <-- FIXED
+      .eq('owner_address', walletAddress);
 
     if (ownedError) {
       console.error('Error getting documents owned by user:', ownedError);
       return [];
     }
 
-    // ✅ Get invitations where user is signer
+    // Get invitations where user is signer
     const { data: invitations, error: invError } = await this.supabase
-      .from('invitations')
-      .select('document_id')
+      .from('document_signers')
+      .select('document_id')
      .eq('signer_address', walletAddress);
 
     if (invError) {
       console.error('Error getting user invitations:', invError);
       return ownedDocs as Document[];
     }
 
-    const invitedDocIds = (invitations as { document_id: string }[]).map(i => i.document_id);
+    const invitedDocIds = (invitations as { document_id: string }[]).map(i => i.document_id);
 
-    // ✅ Get documents where user is invited
      // For document_signers table, we don't have status field
      // This method might need to be redesigned or use a different table
      // Map to document_signers table structure
        .from('document_signers')
        .from('document_signers')
        .insert([{
  async getDocumentById(id: string): Promise<Document | null> {
          signer_address: invitationData.wallet_address,
          is_required: true,
          added_by: invitationData.wallet_address, // This should be the document owner
    signersData: string[]
          documents (*)
        .eq('signer_address', walletAddress);
         console.error('Error getting documents by invitations:', docsError);
        console.error('Error getting invitation for status update:', error);
         invitedDocs = docs as Document[];
       }
      // Map document_signers to Invitation format
      return data.map((signer: any) => ({
        id: signer.id,
        document_id: signer.document_id,
        wallet_address: signer.signer_address,
        status: 'pending', // Default status
        created_at: signer.added_at,
      })) as Invitation[];
 
-    // ✅ Combine and remove duplicates
+    // Combine and remove duplicates
     const allDocs = [...(ownedDocs as Document[]), ...invitedDocs];
     const uniqueDocs = allDocs.filter(
       (doc, idx, arr) => arr.findIndex(d => d.id === doc.id) === idx
     );
      // Map document_signers to InvitationWithDocument format
      return data.map((signer: any) => ({
        id: signer.id,
        document_id: signer.document_id,
        wallet_address: signer.signer_address,
        status: 'pending', // Default status
        created_at: signer.added_at,
        documents: signer.documents,
      // Map document_signers to Invitation format
      return data.map((signer: any) => ({
        id: signer.id,
        document_id: signer.document_id,
        wallet_address: signer.signer_address,
        status: 'pending', // Default status
        created_at: signer.added_at,
      // Return mapped data
      return {
        id: data.id,
        document_id: data.document_id,
        wallet_address: data.signer_address,
      for (const signerAddress of signersData) {
        const invitation = await this.createInvitation({
          document_id: document.id,
          wallet_address: signerAddress,
          status: 'pending'
        });
        document_id: data.document_id,
        wallet_address: data.signer_address,
        status: 'pending',
        created_at: data.added_at,
      } as Invitation;
     return uniqueDocs;
   } catch (error) {
     console.error('Unexpected error while getting user documents:', error);
     return [];
   }
 }