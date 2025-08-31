import { createClient } from '@supabase/supabase-js';

// Check for environment variables
if (!process.env.SUPABASE_URL) {
  console.error('SUPABASE_URL is not set');
}
if (!process.env.SUPABASE_SERVICE_ROLE_KEY) {
  console.error('SUPABASE_SERVICE_ROLE_KEY is not set');
}
if (!process.env.SUPABASE_ANON_KEY) {
  console.error('SUPABASE_ANON_KEY is not set');
}
if (!process.env.OPEN_DOCS_BUCKET) {
  console.error('OPEN_DOCS_BUCKET is not set');
}
if (!process.env.ENCRYPTED_DOCS_BUCKET) {
  console.error('ENCRYPTED_DOCS_BUCKET is not set');
}

// Client with service_role for file uploads (bypasses RLS)
const supabaseAdmin = createClient(
  process.env.SUPABASE_URL!,
  process.env.SUPABASE_SERVICE_ROLE_KEY!
);

// Client with anon_key for getting public URLs
const supabase = createClient(
  process.env.SUPABASE_URL!,
  process.env.SUPABASE_ANON_KEY!
);

export type BucketName = string;

/**
 * Automatically selects bucket based on is_public flag
 * @param is_public if true - open_docs, if false - encrypted_docs
 * @returns bucket name
 */
export function getBucketName(is_public: boolean): BucketName {
  const bucketName = is_public ? process.env.OPEN_DOCS_BUCKET! : process.env.ENCRYPTED_DOCS_BUCKET!;
  console.log(`Selected bucket: ${bucketName} for is_public=${is_public}`);
  return bucketName;
}

/**
 * Uploads file to specified Supabase Storage bucket
 * @param bucketName bucket name
 * @param path path inside bucket (e.g., 'user1/file.pdf')
 * @param file File | Blob | Buffer
 * @returns {Promise<string | null>} Path to file in bucket or null
 */
export async function uploadFileToBucket(bucketName: BucketName, path: string, file: File | Blob | Buffer): Promise<string | null> {
  console.log(`Attempting to upload file to bucket ${bucketName} at path ${path}`);
  console.log('File size:', file instanceof File ? file.size : 'not File');
  console.log('SUPABASE_URL:', process.env.SUPABASE_URL?.substring(0, 20) + '...');
  console.log('SERVICE_ROLE_KEY length:', process.env.SUPABASE_SERVICE_ROLE_KEY?.length);
  
  const { data, error } = await supabaseAdmin.storage.from(bucketName).upload(path, file, {
    upsert: true,
  });
  if (error) {
    console.error('Error uploading file to bucket:', error);
    console.error('Error details:', {
      message: error.message,
      name: error.name,
      statusCode: (error as any).statusCode,
      error: (error as any).error
    });
    return null;
  }
  console.log('File uploaded successfully:', data);
  return data?.path || null;
}

/**
 * Get public URL for file in specified bucket
 * @param bucketName bucket name
 * @param path path inside bucket (e.g., 'user1/file.pdf')
 * @returns {string} Public URL
 */
export function getPublicUrlFromBucket(bucketName: BucketName, path: string): string {
  const { data } = supabase.storage.from(bucketName).getPublicUrl(path);
  return data.publicUrl;
}

/**
 * Uploads file to specified bucket and returns public URL
 * @param bucketName bucket name
 * @param path path inside bucket (e.g., 'user1/file.pdf')
 * @param file File | Blob | Buffer
 * @returns {Promise<string | null>} Public URL or null
 */
export async function uploadAndGetPublicUrl(bucketName: BucketName, path: string, file: File | Blob | Buffer): Promise<string | null> {
  console.log('Starting uploadAndGetPublicUrl');
  const uploadedPath = await uploadFileToBucket(bucketName, path, file);
  if (!uploadedPath) {
    console.error('uploadFileToBucket returned null');
    return null;
  }
  console.log('File uploaded, getting public URL for path:', uploadedPath);
  const publicUrl = getPublicUrlFromBucket(bucketName, uploadedPath);
  console.log('Got public URL:', publicUrl);
  return publicUrl;
}

/**
 * Uploads file to automatically selected bucket based on is_public
 * @param is_public if true - uploads to open_docs, if false - to encrypted_docs
 * @param path path inside bucket
 * @param file file to upload
 * @returns public URL or null
 */
export async function uploadAndGetPublicUrlByType(is_public: boolean, path: string, file: File | Blob | Buffer): Promise<string | null> {
  const bucketName = getBucketName(is_public);
  return uploadAndGetPublicUrl(bucketName, path, file);
}