require_relative '../src/window_geometry'
G=WorkspaceNative::WindowGeometry
def ok(x,label);raise label unless x;puts "PASS #{label}";end
areas=[[0,0,2560,1400],[-1920,100,1920,1040],[2560,-600,3840,2100]]
ok(G.fit([-1800,200,900,620],areas)==[-1800,200,900,620],'negative X monitor preserved')
ok(G.fit([3000,-500,850,700],areas)==[3000,-500,850,700],'negative Y monitor preserved')
ok(G.fit([-1800,200,900,620],areas.first(1))==[0,200,900,620],'unplugged monitor restores on primary')
ok(G.fit([-600,900,800,700],areas)==[-800,440,800,700],'partially offscreen restored within actual work area')
ok(G.fit([2600,-550,10000,4000],areas)==[2560,-600,3840,2100],'oversized restored into selected monitor')
ok(G.fit([5,5,90,90],[[0,0,320,240]])==[0,0,320,240],'small monitor min constraints respect display')
ok(G.fit([0,0,0,10],areas).nil?,'invalid bounds rejected')
