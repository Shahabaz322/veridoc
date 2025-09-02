@@ .. @@
 export async function GET(
   _req: NextRequest,
   { params }: { params: { id: string } }
 ) {
   const resolvedParams = await params;
-  const id = Number(resolvedParams.id);
-  if (isNaN(id))
-    return NextResponse.json({ error: "Incorrect id" }, { status: 400 });
+  const id = resolvedParams.id; // Keep as string since it's UUID
   const doc = await orm.getDocumentById(id);
   if (!doc)
     return NextResponse.json({ error: "Document not found" }, { status: 404 });
   return NextResponse.json(doc);
 }