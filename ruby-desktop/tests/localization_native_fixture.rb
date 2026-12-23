require_relative '../src/workspace'
include WorkspaceNative
Wx::App.run do
  api=WorkspaceApi.new(base:ENV.fetch('TEST_API'),token:ENV.fetch('TEST_TOKEN'),flavor:'orbis',test_mode:true)
  frame=WorkspaceFrame.new(api,api.request('session'),preferences:ENV.fetch('DOCK_PREF'),debug_file:ENV.fetch('DOCK_DEBUG'))
  frame.show
  timer=Wx::Timer.new(frame);stage=0
  frame.evt_timer(timer.get_id) do
    next if frame.instance_variable_get(:@busy)
    begin
      locale=%w[en pt fr es][stage]
      if locale
        raise "Default not English: #{I18n.locale}" if stage==0&&I18n.locale!='en'
        I18n.select(locale)
        frame.navigate('tasks');frame.refresh_tools;I18n.refresh(frame)
        nav=DockFrame::LABELS['tasks']
        puts "LOCALE=#{locale} NAV=#{I18n.render(nav)}"
        raise 'translation not applied' unless I18n.render(nav)=={'en'=>'Tasks','pt'=>'Tarefas','fr'=>'Tâches','es'=>'Tareas'}[locale]
        raise 'user phrases translated' unless I18n.render('Tarefas')=='Tarefas'
      else
        a={'enabled'=>true,'dayTheme'=>'Claro','nightTheme'=>'Grafite','dayStart'=>'07:00','nightStart'=>'19:00'}
        frame.instance_variable_set(:@orbis_auto_theme,a);frame.refresh_automatic_theme
        raise 'scheduler not applied' unless frame.instance_variable_get(:@orbis_appearance)['theme']==AutoTheme.active(a)
        frame.instance_variable_set(:@orbis_auto_theme,a.merge('enabled'=>false));frame.refresh_automatic_theme
        raise 'manual theme not restored' unless frame.instance_variable_get(:@orbis_appearance)['theme']==frame.instance_variable_get(:@orbis_manual_appearance)['theme']
        puts 'PASS automatic theme active and manual restored';timer.stop;frame.close
      end
      stage+=1
    rescue StandardError=>e;warn e.full_message;exit! 1
    end
  end
  timer.start(650)
end
