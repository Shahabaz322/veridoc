@@ .. @@
       formData.append("file", file);
       formData.append("title", title);
       formData.append("hash", fileHash);
-      // FIXED: Changed from 'creator_address' to 'owner_address' to match database schema
       formData.append("owner_address", account);
       formData.append("is_public", String(isPublic));