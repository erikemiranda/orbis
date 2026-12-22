require_relative '../src/workspace'
require_relative '../src/orbis_features'
Wx::App.run do
  set_appearance(Wx::App::Appearance::Dark) if respond_to?(:set_appearance)
  api=WorkspaceApi.new(base:ENV.fetch('TEST_API'),token:ENV.fetch('TEST_TOKEN'),flavor:'orbis',test_mode:true)
  session=api.request('session')
  frame=WorkspaceNative::WorkspaceFrame.new(api,session,preferences:ENV.fetch('DOCK_PREF'),debug_file:ENV.fetch('DOCK_DEBUG'))
  frame.show
  stage=0
  timer=Wx::Timer.new(frame)
  frame.evt_timer(timer.get_id) do
    next if frame.instance_variable_get(:@busy)
    begin
      warn "STAGE #{stage}"
      if ENV['TEST_MEMBER']=='1'
        raise 'Manager exposed to scoped member' if frame.layout_model.instance_variable_get(:@allowed).include?('manager')
        raise 'Scoped profile may mutate' if frame.instance_variable_get(:@write)
        state=frame.instance_variable_get(:@state)
        raise 'Private room leaked' if Array(state['chatChannels']).any?{|x|x['title']=='Diretoria'}
        frame.navigate('chat')
        puts 'PASS scoped read-only member: no private room/report access'
        timer.stop;frame.close;next
      end
      case stage
      when 0
        frame.apply_orbis_appearance({'theme'=>'Claro','accent'=>'Personalizada','hex'=>'#eeeeee','font'=>'Sans-serif do sistema','size'=>'Grande'},true)
        raise 'Appearance contrast failed' unless frame.contrast_ratio(frame.accessible_accent('#eeeeee','#eff3f4'),'#eff3f4')>=4.5
        frame.navigate('team')
      when 1
        raise 'Roster not loaded' if frame.instance_variable_get(:@orbis_members).empty?
        frame.navigate('manager')
      when 2
        next unless frame.instance_variable_get(:@orbis_report)
        report=frame.instance_variable_get(:@orbis_report)
        raise 'Manager report invalid' unless report['totals'].is_a?(Hash)
        frame.apply_orbis_appearance({'theme'=>'Grafite'},true)
        frame.navigate('chat')
      when 3
        frame.navigate('tasks')
        stage+=1
        frame.token_dialog('Teste QR','orbis1|https://192.168.0.1:8765|'+'a'*64+'|'+'b'*43,'Código sintético')
        next
      when 4
        stage+=1
        frame.appearance_dialog
        next
      when 5
        stage+=1
        frame.tour
        next
      when 6
        puts 'PASS native Orbis appearance/contrast, scoped members, real report render, native chat/task navigation, QR/appearance/tour dialog smoke'
        timer.stop;frame.close
      end
      stage+=1
    rescue StandardError=>e
      warn e.full_message;exit 1
    end
  end
  timer.start(900)
end
