require_relative '../src/orbis_palette'
css=File.read(File.expand_path('../../web/public/style.css',__dir__))
source=css.scan(/([^{}]+)\{([^{}]*)\}/).filter_map do |selector,body|
  next unless body.include?('--tone-1b2227:')
  theme=case selector
  when /data-theme="black"/ then 'Preto puro'
  when /data-theme="light"/ then 'Claro'
  when /data-theme="sepia"/ then 'Sépia / quente'
  else 'Grafite'
  end
  [theme,body.scan(/--tone-([a-f0-9]{6}):(#(?:[a-f0-9]{6})(?![a-f0-9]));?/).to_h.transform_keys{|k|"##{k}"}]
end.to_h
raise 'Missing four visual palettes' unless source.keys.sort==WorkspaceNative::ORBIS_DEFAULT_TONES.keys.sort
source.each do |theme,colors|
  raise "Palette differs: #{theme}" unless colors==WorkspaceNative::ORBIS_TONES[theme]
  puts "PASS #{theme}: #{colors.size} exact original neutral colour tokens"
end

raise 'Expected 30 unique complete themes' unless WorkspaceNative::ORBIS_TONES.size==30&&WorkspaceNative::ORBIS_TONES.values.uniq.size==30
def rgb_lum(hex)
  v=hex.delete_prefix('#').scan(/../).map{|x|c=x.to_i(16)/255.0;c<=0.04045 ? c/12.92 : ((c+0.055)/1.055)**2.4}
  v.zip([0.2126,0.7152,0.0722]).sum{|n,w|n*w}
end
def contrast(a,b);x,y=[rgb_lum(a),rgb_lum(b)].sort;(y+0.05)/(x+0.05);end
WorkspaceNative::ORBIS_THEME_PROFILES.each_key do |name|
  palette=WorkspaceNative::ORBIS_TONES.fetch(name)
  raise "incomplete #{name}" unless palette.keys.sort==WorkspaceNative::ORBIS_DEFAULT_TONES['Grafite'].keys.sort
  raise "bad color #{name}" unless palette.values.all?{|v|v.match?(/\A#[0-9a-f]{6}\z/)}
  controls=%w[#1b2227 #222d34 #253239 #202930];texts=%w[#e6f3f2 #b6c4c9]
  combos=controls.product(texts).map{|bg,fg|contrast(palette[bg],palette[fg])};min=combos.min
  raise "low foreground contrast #{name}: #{min.round(2)}" if min<4.5
  puts "PASS #{name}: #{palette.size} tones, minimum contrast #{min.round(2)}:1"
end
