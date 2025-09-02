import { NextRequest, NextResponse } from 'next/server';
import { DocumentInvitationORM } from '@/storage/database/documentInvitationORM';
import { CreateDocumentInput } from '@/storage/database/types';
import { uploadAndGetPublicUrlByType } from '@/storage/bucket/bucket';

const orm = new DocumentInvitationORM(process.env.SUPABASE_URL!, process.env.SUPABASE_SERVICE_ROLE_KEY!);

export async function POST(req: NextRequest) {
  // Check Content-Type
  const contentType = req.headers.get('content-type') || '';
  if (!contentType.startsWith('multipart/form-data')) {
    return NextResponse.json({ error: 'Expected multipart/form-data' }, { status: 400 });
  }

  // Parse formData
  const formData = await req.formData();
  const file = formData.get('file') as File ;
  const title = formData.get('title') as string | null;
  const hash = formData.get('hash') as string | null;
  const owner_address = formData.get('owner_address') as string | null; // ✅ renamed
  const encrypted_aes_key_for_owner = formData.get('encrypted_aes_key_for_owner') as string | null; // ✅ renamed
  const is_public = formData.get('is_public') as string | null;
  const file_size = file.size;
  const file_type = file.type;

  if (!file || !title || !hash || !owner_address || is_public === null) {
    return NextResponse.json({ error: 'Not all fields are filled' }, { status: 400 });
  }

  const isPublic = is_public === 'true';
  const isEncrypted = !isPublic; // if not public, then encrypted

  // If document is encrypted, AES key is required
  if (isEncrypted && !encrypted_aes_key_for_owner) {
    return NextResponse.json({ error: 'Encrypted documents require encrypted_aes_key_for_owner' }, { status: 400 });
  }

  // Path for file in bucket (sanitize file name from special characters)
  const sanitizedFileName = file.name
    .replace(/[^\w\-_.]/g, '_') // replace special characters with _
    .replace(/_{2,}/g, '_'); // remove duplicate _

  const filePath = `${owner_address}/${Date.now()}_${sanitizedFileName}`;
  const publicUrl = await uploadAndGetPublicUrlByType(isPublic, filePath, file);
  if (!publicUrl) {
    return NextResponse.json({ error: 'File upload error' }, { status: 500 });
  }

  const docData: CreateDocumentInput = {
  title,
  document_hash: hash,   // ✅ use correct field
  owner_address,
  file_path: publicUrl,
  is_public: !isEncrypted,   // ✅ inverse of is_encrypted
  // Add required fields from interface
  file_size,
  file_type,
};


  const doc = await orm.createDocument(docData);
  if (!doc) return NextResponse.json({ error: 'Error creating document' }, { status: 500 });
  return NextResponse.json(doc);
}
