require 'digest'
require 'json'
require_relative '../src/pairing_qr'
expected={
  150=>[49,'86b03643e5be3159bde5472555ea6d92d677c98f7d3d5079d0ad56870f6049bc'],
  250=>[57,'75907551a54ad01516198ca5735a650eb79ce2f2448f1f6216a391e91d29c2ac'],
  300=>[77,'cb2206bb44d72b1b5ba3a6039bf99b78b87e159f0b327a8344f3e35d9ba0fecc']
}
expected.each do |n,(size,hash)|
 m=WorkspaceNative::PairingQR.encode('a'*n)
 raise 'QR mismatch' unless m.size==size&&m.all?{|r|r.size==size&&r.all?{|c|c==true||c==false}}&&Digest::SHA256.hexdigest(JSON.generate(m))==hash
end
puts 'PASS QR version 8/10/15 byte-mode matrices match reference'
