# frozen_string_literal: true
module WorkspaceNative
  module AutoTheme
    DEFAULT={'enabled'=>false,'dayTheme'=>'Claro','nightTheme'=>'Grafite','dayStart'=>'07:00','nightStart'=>'19:00'}.freeze
    def self.valid_time?(value);value.is_a?(String)&&value.match?(/\A(?:[01]\d|2[0-3]):[0-5]\d\z/);end
    def self.normalize(raw,themes)
      result=DEFAULT.merge(raw.is_a?(Hash) ? raw : {})
      result['enabled']=result['enabled']==true
      %w[dayTheme nightTheme].each{|k|result[k]=DEFAULT[k] unless themes.include?(result[k])}
      %w[dayStart nightStart].each{|k|result[k]=DEFAULT[k] unless valid_time?(result[k])}
      result['enabled']=false if result['dayStart']==result['nightStart']
      result
    end
    def self.active(schedule,now=Time.now)
      return nil unless schedule['enabled']
      clock=now.strftime('%H:%M');day=schedule['dayStart'];night=schedule['nightStart']
      daytime=day<night ? (clock>=day&&clock<night) : (clock>=day||clock<night)
      schedule[daytime ? 'dayTheme' : 'nightTheme']
    end
  end
end
