require_relative '../src/workspace'
require 'json'
Wx::App.run do
  set_appearance(Wx::App::Appearance::Dark) if respond_to?(:set_appearance)
  api=WorkspaceApi.new(base:ENV.fetch('TEST_API'),token:ENV.fetch('TEST_TOKEN'),flavor:'orbis',test_mode:true,owner_host:true)
  session=api.request('session');frame=WorkspaceNative::WorkspaceFrame.new(api,session,preferences:ENV.fetch('DOCK_PREF'),debug_file:ENV.fetch('DOCK_DEBUG'));frame.show;frame.set_size([1440,900]);frame.navigate('home')
  cases=WorkspaceNative::OrbisFeatures::THEMES.keys.map{|t|[t,'JetBrains Mono']}
  cases+=WorkspaceNative::OrbisFeatures::FONTS.keys.map{|f|['Grafite',f]}
  i=0; pending=false; timer=Wx::Timer.new(frame)
  frame.evt_timer(timer.get_id) do
    next if frame.instance_variable_get(:@busy)
    begin
      if i==cases.length
        frame.apply_orbis_appearance({'theme'=>'Lavanda','font'=>'Fonte instalada','customFace'=>'DejaVu Sans'},true)
        raise 'custom font not persisted' unless JSON.parse(File.read(frame.orbis_pref_path))['customFace']=='DejaVu Sans'
        raise 'custom font not set' unless frame.instance_variable_get(:@font_face)=='DejaVu Sans'
        frame.load_orbis_appearance
        raise 'custom font not restored' unless frame.instance_variable_get(:@font_face)=='DejaVu Sans'
        puts 'PASS custom installed font, persistence and reload';timer.stop;frame.close;next
      end
      theme,font=cases[i]
      unless pending
        frame.apply_orbis_appearance({'theme'=>theme,'font'=>font,'accent'=>'Do tema'},true)
        pending=true;next
      end
      raise "theme #{theme} not applied" unless frame.instance_variable_get(:@orbis_appearance)['theme']==theme
      raise "font #{font} not applied" unless frame.instance_variable_get(:@font_face)==WorkspaceNative::OrbisFeatures::FONTS[font]
      colors=WorkspaceNative::OrbisFeatures::THEMES[theme];bg=frame.instance_variable_get(:@bg);actual=format('#%02x%02x%02x',bg.red,bg.green,bg.blue);raise "theme background wrong #{theme}" unless colors[0]==actual
      raise "home content not present for #{theme}" unless Array(frame.instance_variable_get(:@panels).keys).include?('home')
      if i<30
        # Synthetic desktop display only; capture real application pixels.
        file=File.join(ENV.fetch('THEME_CAPTURE_DIR'),format('%02d.png',i));system('import','-display',ENV.fetch('DISPLAY'),'-window','root',file) or raise 'capture failed'
      end
      puts "PASS #{theme} / #{font}";i+=1;pending=false
    rescue StandardError=>e;warn e.full_message;exit 1;end
  end
  timer.start(500);true
end
