{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set chunks = (cin + 127) // 128 %}
{% set depthwise = cin == cout == groups and groups > 1 %}
{% set pixel_rows = chunks if depthwise or padding == 0 else 1 %}
{% set short_address = padding and 1 < chunks <= 3 %}
{% set grouped_address = short_address and chunks == 3 and cin % 4 == 0 and (h*w) % 4 == 0 and (h*w // 4)*chunks <= 255 %}
{% set group_step = (h*w // 4)*chunks %}
{% set lane_step = h * w % cin %}
{% set row_step = (h * w // cin) * chunks %}
{% set plane = h * w %}
{% set batch = 16 if padding and chunks == 1 and plane % 16 == 0 and cin % 16 == 0 and plane // 16 <= 255 else 1 %}
{# With an even plane and stride 2, the center tap always has an even
   lane. Its right neighbor is in bounds and shares that physical row. #}
{% set fuse_x = batch > 1 and not depthwise and padding == 1 and stride == 2 and kw == 3 and w % 2 == 0 and 2 * out0_d3 == w %}
{% macro step(reg, n) %}
{% for i in range(0, n|abs, 255) %}{{ 'INC' if n > 0 else 'DEC' }} {{reg}} {{[255, n|abs-i]|min}} ;;{% endfor %}
{% endmacro %}
 SET LR2 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
 SET LR15 CR0 ;;
 {{step('LR15', -padding * (w + 1) * pixel_rows)}}
pixel:
 SET LR1 CR0 {% if depthwise %}; SET LR3 CR0{% endif %} ;;
block:
 LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ; SET LR6 LR15 ; SET LR9 CR0 ;;
 {% if depthwise %}ADD LR6 LR6 LR3 ;;{% endif %}
 SET LR11 LR5 ;;
 {{step('LR11', -padding)}}
tap_y:
 SET LR10 LR6 ; {% if not grouped_address %}SET LR13 CR0 ; {% endif %}SET LR12 LR4 ;;
 {{step('LR12', -padding)}}
tap_x:
 {% if padding %}
 BLT.S LR11 CR0 skip ;;
 BGE.S LR11 {{cr.bounds}}.H skip ;;
 BLT.S LR12 CR0 skip ;;
 BGE.S LR12 {{cr.bounds}}.L skip ;;
 {% endif %}
 {% if depthwise %}
 LD.MULT R0 LR10 {{cr.in0}} ;;
 LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ; B next_tap ;;
 {% else %}
 {% if padding == 0 %}
 SET LR3 LR10 ; SET LR7 CR0 ; SET LR14 {{cr.channels}}.L ;;
 {% else %}
 SET LR3 CR0 ; SET LR7 LR10 ; SET LR14 {{cr.channels}}.L ;;
initial_div:
 BLT.S LR7 {{cr.channels}}.L initial_done ;;
 SUB LR7 LR7 {{cr.channels}}.L ;
 {% if chunks == 1 %}INC LR3 1{% else %}INC LR3 {{chunks}}{% endif %} ; B initial_div ;;
initial_done:
 {% endif %}
 LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 {% if grouped_address %}
 {# Channels spaced cin/4 apart share a lane and differ by a fixed row stride. #}
 SET LR13 {{cr.lane_boundary}}.H ;;
 grouped_channel:
 SET LR8 LR7 ; SET LR14 LR3 ; BLT.S LR7 {{cr.full}}.H grouped_lane ;;
 DEC LR8 128 ; INC LR14 1 ; BLT.S LR7 {{cr.lane_boundary}}.L grouped_lane ;;
 DEC LR8 128 ; INC LR14 1 ;;
 grouped_lane:
 LD.MULT R0 LR14 {{cr.in0}} ;;
 {% for digit_pair in range(4) %}
 MULT.RC.VE LR0 LR8 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 {% if not loop.last %}; INC LR14 {{group_step}}{% endif %} ;;
 MULT.RC.VE LR0 LR8 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 {% if loop.last %}; DEC LR13 1 {% if lane_step %}; INC LR7 {{lane_step}}{% endif %}{% endif %} ;;
 {% if not loop.last %}LD.MULT R0 LR14 {{cr.in0}} ;;{% endif %}
 {% endfor %}
 BEQ LR13 CR0 next_tap ;;
 {{step('LR3', row_step)}}
 {% if lane_step %}
 BLT.S LR7 {{cr.channels}}.L grouped_channel ;;
 SUB LR7 LR7 {{cr.channels}}.L ; INC LR3 {{chunks}} ; B grouped_channel ;;
 {% else %}B grouped_channel ;;{% endif %}
 {% elif batch > 1 %}
 {% macro batched(taps, label, done) %}
 {# Channels spaced cin/batch apart stay in the same lane. Stream their
    coefficient pairs, paying for the lane carry only between batches. #}
 SET LR14 CR0 ;;
 INC LR14 {{cin // batch}} ;;
 {{label}}:
 SET LR8 LR3 ;;
 {% for pair in range(batch) %}
 LD.MULT R0 LR8 {{cr.in0}} ;;
 {% set last = loop.last %}
 {% for x in range(taps) %}
 {% set lane = 'LR7' if x == 0 else 'LR13' %}
 MULT.RC.VE LR0 {{lane}} 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 {% if x == 0 and taps == 2 and pair == 0 %}; SET LR13 LR7{% endif %}{% if loop.last and not last %}; INC LR8 {{plane // batch}}{% endif %} ;;
 MULT.RC.VE LR0 {{lane}} 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 {% if x == 0 and taps == 2 and pair == 0 %}; INC LR13 1{% endif %}{% if loop.last and last %}; DEC LR14 1{% endif %} ;;
 {% endfor %}
 {% endfor %}
 BEQ LR14 CR0 {{done}} ;;
 ADD LR3 LR3 {{cr.plane_rows}} {% if lane_step %}; INC LR7 {{lane_step}}{% endif %} ;;
 {% if lane_step %}
 BLT.S LR7 {{cr.channels}}.L {{label}} ;;
 SUB LR7 LR7 {{cr.channels}}.L ; INC LR3 1 ; B {{label}} ;;
 {% else %}B {{label}} ;;{% endif %}
 {% endmacro %}
 {% if fuse_x %}BEQ LR12 LR4 adjacent_x ;;
 {% endif %}
 {{batched(1, 'batched_channel', 'next_tap')}}
 {% if fuse_x %}
 adjacent_x:
 {{batched(2, 'paired_channel', 'next_y')}}
 {% endif %}
 {% elif padding and chunks == 1 %}
 {# The quotient is the input row and the remainder is already its lane.
    Advance by one spatial plane, correcting the quotient only on carry. #}
 channel:
 LD.MULT R0 LR3 {{cr.in0}} ;;
 MULT.RC.VE LR0 LR7 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ; ADD LR3 LR3 {{cr.plane_rows}} ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 {% if h * w % cin %}
 MULT.RC.VE LR0 LR7 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ; DEC LR14 1 ; INC LR7 {{h * w % cin}} ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 BEQ LR14 CR0 next_tap ;;
 BLT.S LR7 {{cr.channels}}.L channel ;;
 SUB LR7 LR7 {{cr.channels}}.L ; INC LR3 1 ; B channel ;;
 {% else %}
 {# Aligned channel planes keep the lane fixed: one loop test suffices. #}
 MULT.RC.VE LR0 LR7 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ; DEC LR14 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 BLT.S CR0 LR14 channel ;;
 B next_tap ;;
 {% endif %}
 {% else %}
 channel:
 {% if padding == 0 %}
 SET LR8 LR7 ; LD.MULT R0 LR3 {{cr.in0}} ;;
 {% elif short_address %}
 {# At most two chunk crossings: compare the original lane, and
    move the physical row and lane together without a division loop. #}
 SET LR8 LR7 ; SET LR0 LR3 ; BLT.S LR7 {{cr.full}}.H lane_done ;;
 {% if chunks == 3 %}
 DEC LR8 128 ; INC LR0 1 ; BLT.S LR7 {{cr.lane_boundary}}.L lane_done ;;
 {% endif %}
 DEC LR8 128 ; INC LR0 1 ;;
 lane_done:
 LD.MULT R0 LR0 {{cr.in0}} ;;
 SET LR0 CR0 ;;
 {% else %}
 SET LR8 LR7 ; SET LR0 LR3 ;;
lane_div:
 BLT.S LR8 {{cr.full}}.H lane_done ;;
 DEC LR8 128 ; INC LR0 1 ; B lane_div ;;
lane_done:
 LD.MULT R0 LR0 {{cr.in0}} ;;
 SET LR0 CR0 ;;
 {% endif %}
 MULT.RC.VE LR0 LR8 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 LR8 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ; DEC LR14 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0
 {% if short_address and 0 < row_step <= 255 %}; INC LR3 {{row_step}}{% elif short_address and 0 < lane_step <= 255 %}; INC LR7 {{lane_step}}{% endif %} ;;
 BEQ LR14 CR0 next_tap ;;
 {% if padding == 0 %}
 INC LR7 1 ;;
 BLT.S LR7 {{cr.full}}.H channel ;;
 SET LR7 CR0 ; INC LR3 1 ; B channel ;;
 {% else %}
 {% if not short_address or row_step > 255 %}{{step('LR3', row_step)}}{% endif %}
 {% if not short_address or 0 < row_step <= 255 or lane_step > 255 %}{{step('LR7', lane_step)}}{% endif %}
 BLT.S LR7 {{cr.channels}}.L channel ;;
 SUB LR7 LR7 {{cr.channels}}.L ; INC LR3 {{chunks}} ; B channel ;;
 {% endif %}
 {% endif %}
 {% endif %}
 {% if padding %}skip:
  {% if fuse_x %}BEQ LR12 LR4 skip_pair ;;
  {% endif %}
  {% if depthwise %}INC LR1 2{% else %}ADD LR1 LR1 {{cr.channels}}.H{% endif %}{% if fuse_x %}; B next_tap{% endif %} ;;
  {% if fuse_x %}
 skip_pair:
 ADD LR1 LR1 {{cr.channels}}.H ;;
 ADD LR1 LR1 {{cr.channels}}.H ; B next_y ;;
  {% endif %}
 {% endif %}
next_tap:
 {{step('LR10', pixel_rows)}}
 {% if grouped_address %}
 INC LR12 1 ;;
 {% if kw > 1 %}
 SUB LR13 LR12 LR4 ;;
 INC LR13 {{padding}} ;;
 BLT.S LR13 {{cr.taps}}.L tap_x ;;
 {% endif %}
 {% else %}
 INC LR12 1 ; INC LR13 1 ;;
 {% if kw > 1 %}BLT.S LR13 {{cr.taps}}.L tap_x ;;{% endif %}
 {% endif %}
 {% if fuse_x %}next_y:{% endif %}
 {{step('LR6', w * pixel_rows)}}
 INC LR11 1 ; INC LR9 1 ;;
 {% if kh > 1 %}BLT.S LR9 {{cr.taps}}.H tap_y ;;{% endif %}
 {% if cout > 128 and cout % 128 %}
 BEQ LR1 {{cr.weights_end}} last ;;
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; B stored ;;
 last:
 {% endif %}
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
 {% if cout > 128 and cout % 128 %}stored:{% endif %}
 INC LR2 1 {% if depthwise %}; INC LR3 1{% endif %} ; BLT.S LR1 {{cr.weights_end}} block ;;
 {{step('LR15', stride * pixel_rows)}}
 INC LR4 {{stride}} ;;
 BLT.S LR4 {{cr.limits}}.L pixel ;;
 SET LR4 CR0 ; INC LR5 {{stride}} ;;
 {{step('LR15', stride * (w - out0_d3) * pixel_rows)}}
 BLT.S LR5 {{cr.limits}}.H pixel ;;
 HALT ;;
