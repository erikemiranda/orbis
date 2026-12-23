# frozen_string_literal: true
module WorkspaceNative
  # Modal-local shortcuts: accept the main keyboard, shifted +/_ and the
  # numeric keypad, while leaving all unrelated keyboard input untouched.
  module ViewerZoom
    module_function
    def command(event)
      return unless event.control_down && !event.alt_down
      key=event.get_key_code.to_i
      return :in if [43,61,Wx::K_ADD.to_i,Wx::K_NUMPAD_ADD.to_i].include?(key)
      return :out if [45,95,Wx::K_SUBTRACT.to_i,Wx::K_NUMPAD_SUBTRACT.to_i].include?(key)
      return :reset if [48,Wx::K_NUMPAD0.to_i].include?(key)
    end
    def adjacent(steps,current,action)
      case action
      when :in;steps.find{|step|step>current+0.01}
      when :out;steps.reverse.find{|step|step<current-0.01}
      end
    end
  end
end
