# frozen_string_literal: true
require 'json'
require 'fileutils'
require_relative 'native_i18n_catalog'
module WorkspaceNative
  module I18n
    LOCALES={'en'=>'English','pt'=>'Português','fr'=>'Français','es'=>'Español'}.freeze
    class Phrase < String
      attr_reader :key,:parts
      def initialize(value,key,parts=nil);super(value);@key=key;@parts=parts;end
      def +(other);Phrase.new(super(other),nil,[@parts||[self],other].flatten);end
    end
    def self.mark(value,key=value);Phrase.new(value,key);end
    def self.known(value);CATALOG.key?(value) ? mark(value) : value;end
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
      source=value.key;translated=CATALOG.dig(source,locale)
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
