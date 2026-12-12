{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set rem = w % 128 %}
{% set reuse = padding == 0 and kw > 1 and 128 % kw == 0 and w % kw == 0 and stride % kw == 0 %}

{% if padding == 0 and kh * kw <= 32 %}
{# Input pixels are rows of channel chunks. Stream one pixel's channels
   against the coefficient rows for each output-channel block. #}
 SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
 SET LR5 CR0 ;;
pixel:
 SET LR1 CR0 ;;
block:
 LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ;;
 {% for y in range(kh) %}{% for x in range(kw) %}
 SET LR6 LR3 ; SET LR7 CR0 ; SET LR8 {{cr.channels}}.L ;;
 {% set off = (y * w + x) * ((cin + 127) // 128) %}
 {% for n in range(0, off, 255) %}INC LR6 {{[255, off - n] | min}} ;;{% endfor %}
ch_{{y}}_{{x}}:
 LD.MULT R0 LR6 {{cr.in0}} ;;
 LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 LR7 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 LR7 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ; INC LR7 1 ; DEC LR8 1 ;;
 BEQ LR8 CR0 ch_end_{{y}}_{{x}} ;;
 BLT.S LR7 {{cr.full}}.H ch_{{y}}_{{x}} ;;
 SET LR7 CR0 ; INC LR6 1 ; B ch_{{y}}_{{x}} ;;
ch_end_{{y}}_{{x}}:
 {% endfor %}{% endfor %}
 {% if cout > 128 and cout % 128 %}
 BEQ LR1 {{cr.weights_end}} last_block ;;
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; B stored ;;
last_block:
 {% endif %}
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
 {% if cout > 128 and cout % 128 %}stored:{% endif %}
 INC LR2 1 ; BLT.S LR1 {{cr.weights_end}} block ;;
 ADD LR3 LR3 {{cr.skip_column}} ; INC LR4 1 ;;
 BLT.S LR4 {{cr.input_hw}}.L pixel ;;
 SET LR4 CR0 ; ADD LR3 LR3 {{cr.limits}} ; INC LR5 1 ;;
 BLT.S LR5 {{cr.input_hw}}.H pixel ;;
 HALT ;;
{% else %}

{# Advance a packed input column. The padding belongs to the group of
   four columns, not to each individual height vector. #}
{% macro column(row, lane, x, tag) %}
 INC {{x}} 1 {% if w // 128 %}; INC {{row}} {{w // 128}}{% endif %}{% if rem %}; INC {{lane}} {{rem}}{% endif %} ;;
{{tag}}_carry:
 BLT.S {{lane}} {{cr.full}}.H {{tag}}_ready ;;
 DEC {{lane}} 128 ; INC {{row}} 1 ; B {{tag}}_carry ;;
{{tag}}_ready:
{% endmacro %}

{% macro digit(extra='') %}
 MULT.RC.VE LR0 LR14 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 {{extra}} ;;
{% endmacro %}

 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 DEC LR3 {{padding}} ; SET LR5 {{cr.origin}} ; SET LR15 CR0 ;;
 INC LR15 {{(-padding * w - padding) % 128}} ;;
output_x:
 SET LR6 LR5 ; SET LR13 LR15 ; SET LR4 CR0 ;;
 DEC LR4 {{padding}} ;;
output_y:
 SET LR1 CR0 ;;
output_block:
 LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1 ; SET LR7 LR3 ; SET LR8 LR6 ;;
 SET LR14 LR13 ;;
tap_x:
 {% if padding %}
 BLT.S LR7 CR0 skip_x ;;
 BGE.S LR7 {{cr.input_hw}}.L skip_x ;;
 {% endif %}
 {% if reuse %}
 {# Each aligned strip of kw lanes lies wholly within one input row.
    Stream the two coefficient digits for all taps before changing channels. #}
 SET LR10 LR14 ; SET LR11 LR8 ; SET LR12 {{cr.channels}}.L ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 strip_channel:
 SET LR14 LR10 ; LD.MULT R0 LR11 {{cr.in0}} ;;
 {% for tap in range(kw) %}
 {{digit('; LD.MULT.CYCLIC LR1 ' ~ cr.weights ~ ' LR0')}}
 {% if loop.last %}
 {{digit('; LD.MULT.CYCLIC LR1 ' ~ cr.weights ~ ' LR0 ; ADD LR11 LR11 ' ~ cr.plane ~ ' ; DEC LR12 1 ; BLT.S CR1 LR12 strip_channel')}}
 {% else %}
 {{digit('; LD.MULT.CYCLIC LR1 ' ~ cr.weights ~ ' LR0 ; INC LR14 1')}}
 {% endif %}
 {% endfor %}
 SET LR14 LR10 ;;
 {% else %}
 SET LR9 LR4 ; SET LR10 LR8 ;;
tap_y:
 {% if padding %}
 BLT.S LR9 CR0 skip_y ;;
 BGE.S LR9 {{cr.input_hw}}.H skip_y ;;
 {% endif %}
 SET LR11 LR10 ; SET LR12 {{cr.channels}}.L ; LD.MULT R0 LR10 {{cr.in0}} ;;
 LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
channel:
 {{digit('; LD.MULT.CYCLIC LR1 ' ~ cr.weights ~ ' LR0')}}
 {{digit('; LD.MULT.CYCLIC LR1 ' ~ cr.weights ~ ' LR0 ; DEC LR12 1 ; ADD LR11 LR11 ' ~ cr.plane ~ ' ; BEQ LR12 CR1 next_y')}}
 LD.MULT R0 LR11 {{cr.in0}} ; B channel ;;
next_y:
 INC LR9 1 ; INC LR14 1 ; SET LR12 LR4 ;;
 INC LR12 {{kw}} ;;
 BLT.S LR14 {{cr.full}}.H tap_y_check ;;
 DEC LR14 128 ; INC LR10 1 ;;
tap_y_check:
 BLT.S LR9 LR12 tap_y ;;
 DEC LR14 {{kw}} ;;
 INC.MODP2 LR14 LR0 7 ;;
 {% endif %}
next_x:
 SET LR12 LR3 ;;
 INC LR12 {{kh - 1}} ;;
 BGE.S LR7 LR12 finish_taps ;;
 {{column('LR8', 'LR14', 'LR7', 'tap_column')}}
 B tap_x ;;
finish_taps:
 {% if cout > 128 and cout % 128 %}
 BEQ LR1 {{cr.weights_end}} store_tail ;;
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; B store_done ;;
store_tail:
 {% endif %}
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
 {% if cout > 128 and cout % 128 %}store_done:{% endif %}
 INC LR2 1 ; BLT.S LR1 {{cr.weights_end}} output_block ;;
 INC LR4 {{stride}} ; INC LR13 {{stride}} ;;
 BGE.S LR4 {{cr.limits}}.H output_next_x ;;
 BLT.S LR13 {{cr.full}}.H output_y ;;
 DEC LR13 128 ; INC LR6 1 ; B output_y ;;
output_next_x:
 SET LR9 LR3 ;;
 INC LR9 {{stride}} ;;
 BGE.S LR9 {{cr.limits}}.L finish ;;
output_column:
 {{column('LR5', 'LR15', 'LR3', 'main_column')}}
 BLT.S LR3 LR9 output_column ;;
 B output_x ;;
finish:
 HALT ;;
{% if padding %}
skip_y:
 ADD LR1 LR1 {{cr.channels}}.H ; B next_y ;;
skip_x:
 ADD LR1 LR1 {{cr.skip_column}} ; B next_x ;;
{% endif %}
{% endif %}
