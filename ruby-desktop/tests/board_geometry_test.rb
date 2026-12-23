module WorkspaceNative;class WorkspaceFrame;end;end
require_relative '../src/canvas_workspace'
g=WorkspaceNative::BoardGeometry;original={'x'=>100,'y'=>100,'w'=>200,'h'=>100}
g::CORNERS.each do |corner,(sx,sy)|
  r=g.resize(original,corner,sx*40,sy*10,proportional:true)
  raise 'aspect lost' unless (r['w'].to_f/r['h']-2.0).abs<0.03
  raise 'wrong anchor x' unless (sx<0 ? r['x']+r['w']==300 : r['x']==100)
  raise 'wrong anchor y' unless (sy<0 ? r['y']+r['h']==200 : r['y']==100)
  free=g.resize(original,corner,sx*40,sy*10,proportional:false)
  raise 'free geometry' unless free['w']==240&&free['h']==110
end
raise 'minimum' unless g.resize(original,'nw',500,500,proportional:false)=={'x'=>230,'y'=>150,'w'=>70,'h'=>50}
raise 'move' unless g.move(original,12,-32)=={'x'=>112,'y'=>68}
extreme={'x'=>999999,'y'=>-1000000,'w'=>100000,'h'=>1}
g::CORNERS.each_key do |corner|
  r=g.resize(extreme,corner,10000000,-10000000,proportional:true)
  raise 'invalid server bounds' unless r['x'].between?(-1000000,1000000)&&r['y'].between?(-1000000,1000000)&&r['w'].between?(1,100000)&&r['h'].between?(1,100000)
end
puts 'PASS all four anchored proportional and free corners, minimum size, movement and server bounds'
