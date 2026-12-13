{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set depthwise = cin == cout == groups %}
{% set pitch = (in0_d2 + 31) // 32 %}
{% set planar = padding and not depthwise %}
{% set address_step = 1 if planar else pitch %}
{% macro step(reg, n) %}
{% for i in range(0, n|abs, 255) %}{{ 'INC' if n > 0 else 'DEC' }} {{reg}} {{[255, n|abs-i]|min}} ;;{% endfor %}
{% endmacro %}
{% macro coeff() %}LD.MULT.CYCLIC LR1 {{cr.weights}} LR0{% endmacro %}
{% macro digit(src, first=false, fetch=true) %}
 MULT.RC.VE LR0 {{src}} 0 LR0 {{full}} {{qi}} ; ACC.ADD{% if first %}.FIRST{% endif %} ; INC LR1 1{% if fetch %} ; {{coeff()}}{% endif %}
{% endmacro %}
{% macro scalars(n, loop_rows=false) %}
 {% for c in range(n) %}
 {{digit('LR7')}} ;;
 {{digit('LR7')}}{% if not loop.last %} ; INC LR7 1{% elif loop_rows %} ; INC LR3 1 ; DEC LR14 32{% endif %} ;;
 {% endfor %}
{% endmacro %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
 SET LR5 CR0 ; SET LR15 CR0 ;;
 {% for i in range(padding) %}SUB LR15 LR15 {{cr.row_steps}} ;;{% endfor %}
 {{step('LR15', -padding * address_step)}}
pixel:
 SET LR1 CR0 ; SET LR8 CR0 ;;
block:
 {{coeff()}} ;;
 {{digit('CR1', true)}} ;;
 {{digit('CR1', fetch=false)}} ; SET LR6 LR15 ; SET LR9 CR0 ;;
 SET LR11 LR5 ;;
 {{step('LR11', -padding)}}
tap_y:
 SET LR10 LR6 ; SET LR13 CR0 ; SET LR12 LR4 ;;
 {{step('LR12', -padding)}}
tap_x:
 {% if padding %}
 BLT.S LR11 CR0 skip ;;
 BGE.S LR11 {{cr.bounds}}.H skip ;;
 BLT.S LR12 CR0 skip ;;
 BGE.S LR12 {{cr.bounds}}.L skip ;;
 {% endif %}
 {% if depthwise %}
 ADD LR3 LR10 LR8 ; SET LR14 LR8 ; SET LR7 CR0 ;;
 {% for part in range(4) %}
 {% if pitch % 4 %}
 BLT.S LR14 {{cr.channels}}.L quadrant_{{part}} ;;
 INC LR1 {{2 * (4 - part)}} ; B next_tap ;;
 quadrant_{{part}}:
 {% endif %}
 LD.MULT.CYCLIC LR3 {{cr.in0}} LR0 ;;
 {% for digit in range(2) %}
 LD.MULT R0 LR1 {{cr.weights}} ;;
 MULT.RC.VV LR7 R0 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1
 {% if loop.last and part != 3 %}; INC LR3 1 ; DEC LR7 32{% endif %} ;;
 {% endfor %}
 {% if pitch % 4 and part != 3 %}INC LR14 1 ;;{% endif %}
 {% endfor %}
 {% elif planar %}
 {# Split the planar flat view index into stored pixel and channel. #}
 SET LR3 CR0 ; SET LR7 LR10 ; SET LR14 {{cr.channels}}.L ;;
 {{coeff()}} ;;
planar_div:
 BLT.S LR7 {{cr.full}}.H planar_channel ;;
 SUB LR7 LR7 {{cr.full}}.H ; INC LR3 {{pitch}} ; B planar_div ;;
planar_channel:
 SET LR8 LR7 ; SET LR0 LR3 ;;
 {% if in0_d2 > 32 %}
 DEC LR8 32 ;;
planar_lane:
 BLT.S LR8 CR0 planar_lane_done ;;
 INC LR0 1 ; DEC LR8 32 ; B planar_lane ;;
planar_lane_done:
 INC LR8 32 ;;
 {% endif %}
 LD.MULT R0 LR0 {{cr.in0}} ;;
 SET LR0 CR0 ;;
 {{digit('LR8')}} ;;
 {{digit('LR8')}} ; DEC LR14 1 ;;
 BEQ LR14 CR0 next_tap ;;
 {% set jump = (h*w // in0_d2) * pitch %}
 {% if jump <= 255 %}
 {{step('LR3', jump)}}
 {% else %}
 SET LR8 CR0 ;;
 {% for bit in range(jump.bit_length() - 1, -1, -1) %}
 ADD LR8 LR8 LR8 ;;
 {% if jump // (2**bit) % 2 %}INC LR8 1 ;;{% endif %}
 {% endfor %}
 ADD LR3 LR3 LR8 ;;
 {% endif %}
 {% if (h*w) % in0_d2 %}
 ADD LR7 LR7 {{cr.tail}}.H ; B planar_div ;;
 {% else %}
 B planar_channel ;;
 {% endif %}
 {% else %}
 SET LR3 LR10 ; SET LR14 {{cr.channels}}.L ; {{coeff()}} ;;
 {% if cin >= 32 %}
channel_row:
 LD.MULT R0 LR3 {{cr.in0}} ; SET LR7 CR0 ;;
 {# Use the loaded row for 32 channels; the two digits stream one ahead. #}
 {{scalars(32, true)}}
 {% if cin >= 64 %}BGE.S LR14 {{cr.full}}.H channel_row ;;{% endif %}
 {% endif %}
 {% if cin % 32 %}
 LD.MULT R0 LR3 {{cr.in0}} ; SET LR7 CR0 ;;
 {{scalars(cin % 32)}}
 {% endif %}
 {% endif %}
 {% if padding %}
 B next_tap ;;
skip:
 SET LR14 {{cr.channels}}.H ;;
 ADD LR1 LR1 LR14 ;;
 {% endif %}
next_tap:
 INC LR10 {{address_step}} ; INC LR12 1 ; INC LR13 1 ;;
 {% if kw > 1 %}BLT.S LR13 {{cr.taps}}.L tap_x ;;{% endif %}
 ADD LR6 LR6 {{cr.row_steps}} ; INC LR11 1 ; INC LR9 1 ;;
 {% if kh > 1 %}BLT.S LR9 {{cr.taps}}.H tap_y ;;{% endif %}
 {% if cout > 128 and cout % 128 %}
 BEQ LR1 {{cr.weights_end}} last ;;
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; B stored ;;
last:
 {% endif %}
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
 {% if cout > 128 and cout % 128 %}stored:{% endif %}
 INC LR2 1 {% if depthwise %}; INC LR8 4{% endif %} ; BLT.S LR1 {{cr.weights_end}} block ;;
 {{step('LR15', stride * address_step)}}
 INC LR4 {{stride}} ;;
 BLT.S LR4 {{cr.limits}}.L pixel ;;
 SET LR4 CR0 ; INC LR5 {{stride}} ; ADD LR15 LR15 {{cr.wrap}} ;;
 BLT.S LR5 {{cr.limits}}.H pixel ;;
 HALT ;;
