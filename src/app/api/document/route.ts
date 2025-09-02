@@ .. @@
   const docData: CreateDocumentInput = {
    title,
    document_hash: hash,
    owner_address,
    file_path: publicUrl,
    is_public: !isEncrypted,
    file_size,
    file_type,
  };