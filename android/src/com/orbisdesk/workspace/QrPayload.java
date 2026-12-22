package com.orbisdesk.workspace;
import java.util.*;
import com.google.zxing.*;
import com.google.zxing.common.HybridBinarizer;
import com.google.zxing.qrcode.QRCodeReader;
final class QrPayload {
 static String decode(byte[] gray,int width,int height)throws Exception{
  PlanarYUVLuminanceSource source=new PlanarYUVLuminanceSource(gray,width,height,0,0,width,height,false);
  Map<DecodeHintType,Object> hints=new EnumMap<>(DecodeHintType.class);hints.put(DecodeHintType.TRY_HARDER,Boolean.TRUE);hints.put(DecodeHintType.CHARACTER_SET,"UTF-8");
  return new QRCodeReader().decode(new BinaryBitmap(new HybridBinarizer(source)),hints).getText();
 }
}
