package com.orbisdesk.workspace;
import com.google.zxing.*;
import com.google.zxing.common.BitMatrix;
import com.google.zxing.qrcode.QRCodeWriter;
import java.util.*;
public final class QrPairingTest {
 static void test(boolean ok,String message){if(!ok)throw new AssertionError(message);System.out.println("PASS "+message);}
 public static void main(String[] args)throws Exception{
  String code="orbis1|https://192.168.1.44:8443|"+"f".repeat(64)+"|"+"A-Z_".repeat(10);
  BitMatrix qr=new QRCodeWriter().encode(code,BarcodeFormat.QR_CODE,480,480);
  int width=640,height=480;byte[] frame=new byte[width*height];Arrays.fill(frame,(byte)255);
  for(int y=0;y<480;y++)for(int x=0;x<480;x++)if(qr.get(x,y))frame[y*width+x+80]=0;
  test(QrPayload.decode(frame,width,height).equals(code),"QR generated from full pairing code decoded in NV21 luminance frame");
  test(Pairing.parse(QrPayload.decode(frame,width,height)).code().equals(code),"QR output validated by same strict pairing parser");
  byte[] rotated=new byte[frame.length];for(int y=0;y<height;y++)for(int x=0;x<width;x++)rotated[x*height+(height-1-y)]=frame[y*width+x];
  test(QrPayload.decode(rotated,height,width).equals(code),"rotated portrait camera frame decodes");
  try{Pairing.parse("https://external.example");throw new AssertionError("unsafe QR parsed");}catch(IllegalArgumentException expected){System.out.println("PASS unrelated QR cannot connect");}
 }
}
