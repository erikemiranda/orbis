# frozen_string_literal: true
require 'json'
require 'fileutils'
require_relative 'native_i18n_catalog'
module WorkspaceNative
  module I18n
    LOCALES={'en'=>'English','pt'=>'Português','fr'=>'Français','es'=>'Español'}.freeze
    # Reviewed UI vocabulary; keep original Portuguese IDs and user content.
    REVIEWED={
      'Crie um quadro.'=>{'en'=>'Create a board.','fr'=>'Créer un tableau.','es'=>'Crea un tablero.'},
      'Monte o design de cidades, mapas e moodboards num canvas livre.'=>{'en'=>'Design cities, maps and moodboards on a free canvas.','fr'=>'Concevez des villes, cartes et planches d’inspiration sur un canevas libre.','es'=>'Diseña ciudades, mapas y tableros de inspiración en un lienzo libre.'},
      'Os arquivos excluídos permanecem aqui até a exclusão definitiva.'=>{'en'=>'Deleted files remain here until permanent deletion.','fr'=>'Les fichiers supprimés restent ici jusqu’à leur suppression définitive.','es'=>'Los archivos eliminados permanecen aquí hasta su eliminación definitiva.'},
      'Envie arquivos ou arraste-os para esta área.'=>{'en'=>'Upload or drag files into this area.','fr'=>'Importez ou glissez-déposez des fichiers dans cette zone.','es'=>'Sube o arrastra archivos a esta área.'},
      'Desempenho'=>{'en'=>'Performance','fr'=>'Performances','es'=>'Rendimiento'},
      'Ativar Direct2D experimental'=>{'en'=>'Enable experimental Direct2D','fr'=>'Activer Direct2D expérimental','es'=>'Activar Direct2D experimental'},
      'Desativar Direct2D experimental'=>{'en'=>'Disable experimental Direct2D','fr'=>'Désactiver Direct2D expérimental','es'=>'Desactivar Direct2D experimental'},
      'Direct2D experimental solicitado.'=>{'en'=>'Experimental Direct2D requested.','fr'=>'Direct2D expérimental demandé.','es'=>'Direct2D experimental solicitado.'},
      'Renderização nativa padrão restaurada.'=>{'en'=>'Default native rendering restored.','fr'=>'Rendu natif par défaut restauré.','es'=>'Renderizado nativo predeterminado restaurado.'},
      'Fallback nativo ativo nesta sessão.'=>{'en'=>'Native fallback active for this session.','fr'=>'Rendu natif de secours actif pour cette session.','es'=>'Renderizado nativo de respaldo activo en esta sesión.'},
      'Renderizador será detectado ao abrir o canvas.'=>{'en'=>'The renderer will be detected when opening a canvas.','fr'=>'Le moteur de rendu sera détecté à l’ouverture du canevas.','es'=>'El renderizador se detectará al abrir un lienzo.'},
      'Renderizador ativo: {0}'=>{'en'=>'Active renderer: {0}','fr'=>'Moteur de rendu actif : {0}','es'=>'Renderizador activo: {0}'},
      'Direct2D experimental aplica-se apenas à Rede de notas e ao Quadro de referências. Não altera drivers e não garante aceleração de hardware ou maior velocidade.'=>{'en'=>'Experimental Direct2D applies only to the note graph and reference board. It does not change drivers or guarantee hardware acceleration or higher speed.','fr'=>'Direct2D expérimental s’applique uniquement au graphe de notes et au tableau de références. Il ne modifie pas les pilotes et ne garantit ni l’accélération matérielle ni une vitesse supérieure.','es'=>'Direct2D experimental se aplica solo al grafo de notas y al tablero de referencias. No cambia los controladores ni garantiza aceleración por hardware o mayor velocidad.'},
      'Ações…'=>{'en'=>'Actions…','fr'=>'Actions…','es'=>'Acciones…'},
      '● Gravar'=>{'en'=>'● Record','fr'=>'● Enregistrer','es'=>'● Grabar'},
      'Expandir módulos'=>{'en'=>'Expand modules','fr'=>'Développer les modules','es'=>'Expandir módulos'},
      'Mostrar quadros'=>{'en'=>'Show boards','fr'=>'Afficher les tableaux','es'=>'Mostrar tableros'},
      'Ocultar quadros'=>{'en'=>'Hide boards','fr'=>'Masquer les tableaux','es'=>'Ocultar tableros'},
      'CATEGORIAS'=>{'en'=>'CATEGORIES','fr'=>'CATÉGORIES','es'=>'CATEGORÍAS'},
      ' / SISTEMA'=>{'en'=>' / SYSTEM','fr'=>' / SYSTÈME','es'=>' / SISTEMA'},
      'SEÇÃO %02d / %02d'=>{'en'=>'SECTION %02d / %02d','fr'=>'SECTION %02d / %02d','es'=>'SECCIÓN %02d / %02d'},
      'Tema manual'=>{'en'=>'Manual theme','fr'=>'Thème manuel','es'=>'Tema manual'},
      'Ativar tema dia/noite'=>{'en'=>'Automatic day/night theme','fr'=>'Thème jour/nuit automatique','es'=>'Tema automático día/noche'},
      'Configure temas separados e horários locais. Ao desligar, o tema manual será restaurado.'=>{'en'=>'Choose day and night themes using local time. Turning this off restores your manual theme.','fr'=>'Choisissez les thèmes de jour et de nuit selon l’heure locale. La désactivation rétablit le thème manuel.','es'=>'Elija temas diurno y nocturno según la hora local. Al desactivar, se restaura el tema manual.'},
      'Perfis de tela'=>{'en'=>'Layout profiles','fr'=>'Profils de disposition','es'=>'Perfiles de diseño'},
      'Novo Perfil'=>{'en'=>'New profile','fr'=>'Nouveau profil','es'=>'Nuevo perfil'},
      'Gerenciar perfis…'=>{'en'=>'Manage profiles…','fr'=>'Gérer les profils…','es'=>'Gestionar perfiles…'},
      'NOTAS'=>{'en'=>'NOTES','fr'=>'NOTES','es'=>'NOTAS'},
      'ARQUIVOS'=>{'en'=>'FILES','fr'=>'FICHIERS','es'=>'ARCHIVOS'},
      'MENSAGENS'=>{'en'=>'MESSAGES','fr'=>'MESSAGES','es'=>'MENSAJES'},
      'PRAZOS PRÓXIMOS'=>{'en'=>'DUE DATES','fr'=>'ÉCHÉANCES','es'=>'VENCIMIENTOS'},
      'Até hoje, inclusive'=>{'en'=>'Due by today','fr'=>'À échéance aujourd’hui ou avant','es'=>'Hasta hoy, inclusive'},
      'Quadros visuais'=>{'en'=>'Visual boards','fr'=>'Tableaux visuels','es'=>'Tableros visuales'}
    }.freeze
    class Phrase < String
      attr_reader :key,:parts
      def initialize(value,key,parts=nil);super(value);@key=key;@parts=parts;end
      def +(other);Phrase.new(super(other),nil,[@parts||[self],other].flatten);end
    end
    def self.mark(value,key=value);Phrase.new(value,key);end
    def self.known(value);(REVIEWED.key?(value)||CATALOG.key?(value)) ? mark(value) : value;end
    def self.locale;@locale||'pt';end
    def self.setup(enabled,path)
      @enabled=enabled
      @path=File.join(File.dirname(path),'language.json')
      saved=(JSON.parse(File.read(@path))['locale'] rescue nil)
      @locale=enabled ? (LOCALES.key?(saved) ? saved : 'en') : 'pt'
    end
    def self.select(code)
      return unless @enabled&&LOCALES.key?(code)
      FileUtils.mkdir_p(File.dirname(@path));tmp=@path+'.tmp'
      File.write(tmp,JSON.generate({'locale'=>code}));File.rename(tmp,@path);@locale=code
    end
    def self.render(value)
      return value unless @enabled&&locale!='pt'&&value.is_a?(Phrase)
      return value.parts.map{|p|render(p)}.join if value.parts
      source=value.key;translated=REVIEWED.dig(source,locale)||CATALOG.dig(source,locale)
      return String.new(value) unless translated
      return String.new(value) if source.start_with?('#')||source.match?(/\A(?:https?:|file:|[A-Z0-9_]+_[A-Z0-9_]+\z)/)||source.include?('*.')&&source.include?('|')
      return translated unless source.match?(/\{\d+\}/)
      parts=source.split(/(\{\d+\})/);ids=[]
      pattern=parts.map{|p|if p.match?(/\A\{\d+\}\z/);ids<<p;'(.*?)';else;Regexp.escape(p);end}.join
      matched=/\A#{pattern}\z/m.match(value)
      return String.new(value) unless matched
      values=ids.zip(matched.captures).to_h
      translated.gsub(/\{\d+\}/){|key|values.fetch(key,key)}
    end
    def self.arg(v)
      case v
      when Phrase;render(v)
      when Array;v.map{|x|arg(x)}
      when Hash;v.transform_values{|x|arg(x)}
      else;v
      end
    end
    def self.install
      constructors=%i[StaticText Button CheckBox Choice Dialog Frame FileDialog MessageDialog ListBox TextEntryDialog PasswordEntryDialog StaticBox]
      constructors.each do |name|
        next unless Wx.const_defined?(name)
        klass=Wx.const_get(name)
        klass.prepend(Module.new do
          define_method(:initialize) do |*a,**k,&b|
            original=a[2]||k[:label]||k[:title]
            @i18n_source_label=original if original.is_a?(Phrase)
            super(*a.map{|v|I18n.arg(v)},**I18n.arg(k),&b)
          end
        end)
      end
      {Wx::Window=>[:set_label,:set_tool_tip,:set_name],Wx::TextCtrl=>[:set_hint],Wx::TopLevelWindow=>[:set_title],Wx::Menu=>[:append,:append_radio_item,:append_check_item,:append_sub_menu],Wx::DC=>[:draw_text,:get_text_extent,:get_multi_line_text_extent],Wx::Frame=>[:set_status_text]}.each do |klass,methods|
        mod=Module.new
        methods.each do |method|
          next unless klass.instance_methods.include?(method)
          mod.define_method(method) do |*a,**k,&b|
            @i18n_source_label=a[0] if method==:set_label
            @i18n_source_tip=a[0] if method==:set_tool_tip
            super(*a.map{|v|I18n.arg(v)},**I18n.arg(k),&b)
          end
        end
        klass.prepend(mod)
      end
      Wx.singleton_class.prepend(Module.new do
        def message_box(*a,**k);super(*a.map{|v|I18n.arg(v)},**I18n.arg(k));end
      end)
    end
    def self.refresh(node)
      label=node.instance_variable_get(:@i18n_source_label);tip=node.instance_variable_get(:@i18n_source_tip)
      node.set_label(label) if label.is_a?(Phrase)&&node.respond_to?(:set_label)
      node.set_tool_tip(tip) if tip.is_a?(Phrase)&&node.respond_to?(:set_tool_tip)
      node.refresh if node.respond_to?(:refresh)
      Array(node.get_children).each{|c|refresh(c)} if node.respond_to?(:get_children)
    end
  end
end
