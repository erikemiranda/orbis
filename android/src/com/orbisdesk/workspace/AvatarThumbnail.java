package com.orbisdesk.workspace;
import android.content.Context;
import android.graphics.*;
import android.media.ExifInterface;
import android.net.Uri;
import java.io.*;

final class AvatarThumbnail {
 static final int MAX_INPUT=20*1024*1024,MAX_OUTPUT=48*1024;
 static String fromUri(Context c,Uri uri)throws Exception{
  byte[] compressed;
  try(InputStream in=c.getContentResolver().openInputStream(uri);ByteArrayOutputStream out=new ByteArrayOutputStream()){
   if(in==null)throw new IOException("Imagem indisponível.");
   byte[] chunk=new byte[32768];int n;while((n=in.read(chunk))!=-1){if(out.size()+n>MAX_INPUT)throw new IOException("Selecione uma imagem de até 20 MB.");out.write(chunk,0,n);}compressed=out.toByteArray();
  }
  BitmapFactory.Options bounds=new BitmapFactory.Options();bounds.inJustDecodeBounds=true;BitmapFactory.decodeByteArray(compressed,0,compressed.length,bounds);
  if(bounds.outWidth<1||bounds.outHeight<1||bounds.outWidth>8192||bounds.outHeight>8192||(long)bounds.outWidth*bounds.outHeight>16L*1024*1024)throw new IOException("Dimensões de imagem inválidas ou excessivas.");
  BitmapFactory.Options opts=new BitmapFactory.Options();int largest=Math.max(bounds.outWidth,bounds.outHeight);opts.inSampleSize=1;while(largest/opts.inSampleSize>1024)opts.inSampleSize*=2;
  Bitmap bitmap=BitmapFactory.decodeByteArray(compressed,0,compressed.length,opts);if(bitmap==null)throw new IOException("Formato de imagem não suportado.");
  Bitmap oriented=bitmap;
  try{
   try{int orientation=new ExifInterface(new ByteArrayInputStream(compressed)).getAttributeInt(ExifInterface.TAG_ORIENTATION,ExifInterface.ORIENTATION_NORMAL);Matrix matrix=new Matrix();
    switch(orientation){case ExifInterface.ORIENTATION_ROTATE_90:matrix.postRotate(90);break;case ExifInterface.ORIENTATION_ROTATE_180:matrix.postRotate(180);break;case ExifInterface.ORIENTATION_ROTATE_270:matrix.postRotate(270);break;case ExifInterface.ORIENTATION_FLIP_HORIZONTAL:matrix.setScale(-1,1);break;case ExifInterface.ORIENTATION_FLIP_VERTICAL:matrix.setScale(1,-1);break;case ExifInterface.ORIENTATION_TRANSPOSE:matrix.setRotate(90);matrix.postScale(-1,1);break;case ExifInterface.ORIENTATION_TRANSVERSE:matrix.setRotate(-90);matrix.postScale(-1,1);break;}
    if(!matrix.isIdentity())oriented=Bitmap.createBitmap(bitmap,0,0,bitmap.getWidth(),bitmap.getHeight(),matrix,true);
   }catch(Exception ignored){}
   int size=Math.min(oriented.getWidth(),oriented.getHeight());Rect src=new Rect((oriented.getWidth()-size)/2,(oriented.getHeight()-size)/2,(oriented.getWidth()+size)/2,(oriented.getHeight()+size)/2);
   Bitmap avatar=Bitmap.createBitmap(128,128,Bitmap.Config.ARGB_8888);try{Canvas canvas=new Canvas(avatar);canvas.drawColor(Color.WHITE);canvas.drawBitmap(oriented,src,new Rect(0,0,128,128),new Paint(Paint.FILTER_BITMAP_FLAG));
    for(int quality=90;quality>=50;quality-=10){ByteArrayOutputStream out=new ByteArrayOutputStream();avatar.compress(Bitmap.CompressFormat.JPEG,quality,out);if(out.size()<=MAX_OUTPUT)return PersonalModel.validAvatar(java.util.Base64.getEncoder().encodeToString(out.toByteArray()));}
    throw new IOException("Não foi possível compactar o avatar.");
   }finally{avatar.recycle();}
  }finally{if(oriented!=bitmap)oriented.recycle();bitmap.recycle();}
 }
 static Bitmap decode(String b64){try{String value=PersonalModel.validAvatar(b64);if(value.isEmpty())return null;byte[] b=java.util.Base64.getDecoder().decode(value);BitmapFactory.Options o=new BitmapFactory.Options();o.inJustDecodeBounds=true;BitmapFactory.decodeByteArray(b,0,b.length,o);if(o.outWidth<1||o.outWidth>128||o.outWidth!=o.outHeight)return null;return BitmapFactory.decodeByteArray(b,0,b.length);}catch(Exception e){return null;}}
}
