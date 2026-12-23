# frozen_string_literal: true
require 'json'
class WorkspaceLayout
  VIEWS=%w[home notes tasks kanban calendar timeline chat files graph boards team manager ai].freeze
  DIRECTIONS=%w[left right top bottom center].freeze
  MAX=4
  attr_reader :tree,:focused
  def initialize(tree=nil,focused=nil,allowed: VIEWS)
    @allowed=allowed & VIEWS
    @allowed=['home'] if @allowed.empty?
    @tree=validate(tree,[]) || {'view'=>@allowed.first}
    @focused=leaves.include?(focused) ? focused : leaves.first
  end
  def self.saved_for_space(saved,space)
    return {} unless saved.is_a?(Hash)
    layouts=saved['space_layouts']
    if layouts.is_a?(Hash)&&layouts[space].is_a?(Hash)
      layouts[space]
    elsif saved['space'].nil?||saved['space']==space
      saved
    else
      {}
    end
  end
  def leaves(t=@tree)
    return [t['view']] if t.key?('view')
    leaves(t['first'])+leaves(t['second'])
  end
  def focus(view)
    return false unless leaves.include?(view)
    @focused=view;true
  end
  def select(view)
    return false unless @allowed.include?(view)
    return focus(view) if leaves.include?(view)
    replace(@focused,{'view'=>view})
    @focused=view;true
  end
  def split(view,target,direction)
    return false unless @allowed.include?(view)&&leaves.include?(target)&&DIRECTIONS.include?(direction)&&view!=target
    existing=leaves.include?(view)
    if direction=='center'
      return focus(view) if existing
      replace(target,{'view'=>view});@focused=view;return true
    end
    return false if !existing && leaves.length>=MAX
    if existing
      @tree=remove(@tree,view)
      return false unless @tree
    end
    side=%w[left top].include?(direction)
    new_leaf={'view'=>view};old_leaf={'view'=>target}
    replace(target,{'axis'=>%w[left right].include?(direction) ? 'x' : 'y','ratio'=>0.5,'first'=>side ? new_leaf : old_leaf,'second'=>side ? old_leaf : new_leaf})
    @focused=view;true
  end
  def close(view)
    return false if leaves.length<=1||!leaves.include?(view)
    @tree=remove(@tree,view);@focused=leaves.first unless leaves.include?(@focused);true
  end
  def reset(view=@focused)
    return false unless @allowed.include?(view)
    @tree={'view'=>view};@focused=view;true
  end
  def direction(x,y,w,h)
    return nil if w<=0||h<=0||x<0||x>w||y<0||y>h
    # Distance to edge, normalized across unequal pane aspect ratios.
    distance,side=[[x.to_f/w,'left'],[1-x.to_f/w,'right'],[y.to_f/h,'top'],[1-y.to_f/h,'bottom']].min_by(&:first)
    distance<0.28 ? side : 'center'
  end
  def to_h;{'tree'=>@tree,'focus'=>@focused};end
  private
  def validate(node,seen)
    return unless node.is_a?(Hash)
    if node.key?('view')
      view=node['view'];return unless @allowed.include?(view)&&!seen.include?(view)&&seen.size<MAX
      seen<<view;return {'view'=>view}
    end
    return unless %w[x y].include?(node['axis'])
    a=validate(node['first'],seen);return unless a
    b=validate(node['second'],seen);return unless b
    r=node['ratio'];r=0.5 unless r.is_a?(Numeric)&&r.finite?&&r.between?(0.1,0.9)
    {'axis'=>node['axis'],'ratio'=>r.to_f,'first'=>a,'second'=>b}
  end
  def replace(view,node)
    walk=lambda do |v|
      if v.key?('view');v['view']==view ? node : v
      else;v.merge('first'=>walk.call(v['first']),'second'=>walk.call(v['second']))
      end
    end
    @tree=walk.call(@tree)
  end
  def remove(t,view)
    return t['view']==view ? nil : t if t.key?('view')
    a=remove(t['first'],view);b=remove(t['second'],view)
    return b unless a
    return a unless b
    t.merge('first'=>a,'second'=>b)
  end
end
