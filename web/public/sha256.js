/* Streaming SHA-256, with no arrayBuffer of an entire WAV. FIPS 180-4.
 * This module hashes original bytes; it performs no audio transforms.
 */
(() => {
  'use strict';
  const K = new Uint32Array([
    0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
    0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
    0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
    0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
    0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,
    0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
    0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,
    0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2
  ]);
  const rotr = (n, c) => (n >>> c) | (n << (32-c));
  class StreamSHA256 {
    constructor() {
      this.state = new Uint32Array([0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19]);
      this.buf = new Uint8Array(64); this.word = new Uint32Array(64);
      this.pending = 0; this.bytes = 0; this.done = false;
    }
    compress(data, off) {
      const W=this.word, S=this.state;
      for(let i=0;i<16;i++){let j=off+i*4;W[i]=(data[j]<<24)|(data[j+1]<<16)|(data[j+2]<<8)|data[j+3];}
      for(let i=16;i<64;i++){const x=W[i-15],y=W[i-2];W[i]=(W[i-16]+(rotr(x,7)^rotr(x,18)^(x>>>3))+W[i-7]+(rotr(y,17)^rotr(y,19)^(y>>>10)))>>>0;}
      let a=S[0],b=S[1],c=S[2],d=S[3],e=S[4],f=S[5],g=S[6],h=S[7];
      for(let i=0;i<64;i++){
        const t1=(h+(rotr(e,6)^rotr(e,11)^rotr(e,25))+((e&f)^(~e&g))+K[i]+W[i])>>>0;
        const t2=((rotr(a,2)^rotr(a,13)^rotr(a,22))+((a&b)^(a&c)^(b&c)))>>>0;
        h=g;g=f;f=e;e=(d+t1)>>>0;d=c;c=b;b=a;a=(t1+t2)>>>0;
      }
      S[0]=(S[0]+a)>>>0;S[1]=(S[1]+b)>>>0;S[2]=(S[2]+c)>>>0;S[3]=(S[3]+d)>>>0;
      S[4]=(S[4]+e)>>>0;S[5]=(S[5]+f)>>>0;S[6]=(S[6]+g)>>>0;S[7]=(S[7]+h)>>>0;
    }
    update(data) {
      if(this.done)throw new Error('Hash finalizado');
      if(!(data instanceof Uint8Array))data=new Uint8Array(data);
      this.bytes+=data.length;let pos=0;
      if(this.pending){let n=Math.min(64-this.pending,data.length);this.buf.set(data.subarray(0,n),this.pending);this.pending+=n;pos+=n;if(this.pending===64){this.compress(this.buf,0);this.pending=0;}}
      for(;pos+64<=data.length;pos+=64)this.compress(data,pos);
      if(pos<data.length){this.buf.set(data.subarray(pos),0);this.pending=data.length-pos;}
      return this;
    }
    hex() {
      if(this.done)throw new Error('Hash finalizado');
      this.done=true;const bits=this.bytes*8, saved=this.pending;
      this.buf.fill(0,saved);this.buf[saved]=128;
      if(saved>=56){this.compress(this.buf,0);this.buf.fill(0);}
      const dv=new DataView(this.buf.buffer);dv.setUint32(56,Math.floor(bits/4294967296));dv.setUint32(60,bits>>>0);
      this.compress(this.buf,0);
      return Array.from(this.state, n=>n.toString(16).padStart(8,'0')).join('');
    }
  }
  if(typeof module!=='undefined' && module.exports)module.exports=StreamSHA256;
  else globalThis.StreamSHA256=StreamSHA256;
})();
