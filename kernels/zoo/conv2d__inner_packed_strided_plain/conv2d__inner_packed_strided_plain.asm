{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set chunks = (cin + 127) // 128 %}
{% set depthwise = cin == cout == groups %}
{% set planar = padding and not depthwise %}
{% set packed = planar %}
{% set paired = packed and h*w % 128 == 64 and cin % 2 == 0 %}
{% set row_address = not planar and not depthwise and cin % 128 == 0 %}
{% set pixel_rows = 1 if planar else (chunks if depthwise or row_address else cin) %}
{% set unroll = depthwise and kh * kw <= 32 %}
{% macro step(reg, n) %}
{% for i in range(0, n|abs, 255) %}{{ 'INC' if n > 0 else 'DEC' }} {{reg}} {{[255, n|abs-i]|min}} ;;{% endfor %}
{% endmacro %}
{% macro coeff() %}LD.MULT.CYCLIC LR1 {{cr.weights}} LR0{% endmacro %}
{% macro digit(operand, first=false) %}
 MULT.RC.{{operand}} 0 LR0 {{full}} {{qi}} ; ACC.ADD{% if first %}.FIRST{% endif %} ; INC LR1 1 ; {{coeff()}}
{% endmacro %}
 SET LR2 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
 SET LR0 CR0 ; SET LR15 CR0 ;;
 {% for i in range(padding) %}SUB LR15 LR15 {{cr.row_steps}}.L ;;{% endfor %}
 {{step('LR15', -padding * pixel_rows)}}
pixel:
 SET LR1 CR0 ; SET LR8 CR0 ;;
block:
 {{coeff()}} ;;
 {{digit('VE LR0 CR1', true)}} ;;
 {{digit('VE LR0 CR1')}} ; SET LR6 LR15 ; SET LR9 CR0 ;;
 SET LR11 LR5 ;;
 {% if depthwise %}ADD LR6 LR6 LR8 ;;{% endif %}
 {{step('LR11', -padding)}}
 {% if unroll %}
 {# Interior windows stream one coefficient ahead, with no per-tap branch. #}
 {% if padding %}
 SET LR12 LR4 ;;
 {{step('LR12', -padding)}}
 BLT.S LR11 CR0 tap_y ;;
 BLT.S LR12 CR0 tap_y ;;
 SET LR13 LR12 ; SET LR10 LR11 ;;
 {% if kw > 1 %}INC LR13 {{kw - 1}} ;;{% endif %}
 {% if kh > 1 %}INC LR10 {{kh - 1}} ;;{% endif %}
 BGE.S LR13 {{cr.bounds}}.L tap_y ;;
 BGE.S LR10 {{cr.bounds}}.H tap_y ;;
 {% endif %}
 SET LR10 LR6 ;;
 {% for y in range(kh) %}
 {% for x in range(kw) %}
 LD.MULT R0 LR10 {{cr.in0}} ;;
 {{digit('VV LR0 R0')}} {% if loop.last %}; ADD LR6 LR6 {{cr.row_steps}}.L{% else %}; INC LR10 {{chunks}}{% endif %} ;;
 {{digit('VV LR0 R0')}} {% if loop.last %}; SET LR10 LR6{% endif %} ;;
 {% endfor %}
 {% endfor %}
 {% if padding %}B store_block ;;{% endif %}
 {% endif %}
 {% if not unroll or padding %}
tap_y:
 SET LR10 LR6 ; SET LR13 CR0 ; SET LR12 LR4 ;;
 {{step('LR12', -padding)}}
tap_x:
 {% if padding %}
 BLT.S LR11 CR0 skip ;;
 BGE.S LR11 {{cr.bounds}}.H skip ;;
 BLT.S LR12 CR0 skip ;;
  BGE.S LR12 {{cr.bounds}}.L skip ;;
  {{coeff()}} ;;
 {% endif %}
 {% if depthwise %}
 LD.MULT R0 LR10 {{cr.in0}} ;;
 {{digit('VV LR0 R0')}} ;;
 {{digit('VV LR0 R0')}} ;;
 {% elif packed %}
 {# Packed groups have no holes: the view's planar word index maps
    directly to a physical row and lane. #}
 SET LR3 CR0 ; SET LR7 LR10 ; SET LR14 {{cr.channels}}.L ;;
 SET LR0 CR0 ;;
 packed_div:
 BLT.S LR7 {{cr.full}}.H packed_channel ;;
 DEC LR7 128 ; INC LR3 1 ; B packed_div ;;
 packed_channel:
 {% if paired %}
 {# Two adjacent channels advance one whole pair of plane strides.
    Select a loop for each initial half, so the carry is static. #}
 SET LR8 LR7 ;;
 INC LR8 64 ;;
 BGE.S LR8 {{cr.full}}.H packed_upper ;;
 {% for upper in [false, true] %}
 {% if upper %}
 packed_upper:
 DEC LR8 128 ;;
 {% endif %}
 packed_pair_{{loop.index}}:
 LD.MULT R0 LR3 {{cr.in0}} ;;
 {{digit('VE LR0 LR7')}} ; ADD LR3 LR3 {{cr.wrap}} ;;
 {{digit('VE LR0 LR7')}} {% if upper %}; INC LR3 1{% endif %} ;;
 LD.MULT R0 LR3 {{cr.in0}} ; DEC LR14 2 ;;
 {{digit('VE LR0 LR8')}} ; ADD LR3 LR3 {{cr.wrap}} ;;
 {{digit('VE LR0 LR8')}} {% if not upper %}; INC LR3 1{% endif %} ; BNE LR14 CR0 packed_pair_{{loop.index}} ;;
 B next_tap ;;
 {% endfor %}
 {% else %}
 LD.MULT R0 LR3 {{cr.in0}} ;;
 {{digit('VE LR0 LR7')}} ; ADD LR3 LR3 {{cr.wrap}} ;;
 {{digit('VE LR0 LR7')}} ; DEC LR14 1 ;;
 BEQ LR14 CR0 next_tap ;;
 {{step('LR7', h*w % 128)}}
 BLT.S LR7 {{cr.full}}.H packed_channel ;;
 DEC LR7 128 ; INC LR3 1 ; B packed_channel ;;
 {% endif %}
 {% elif planar %}
 SET LR3 CR0 ; SET LR7 LR10 ; SET LR14 {{cr.channels}}.L ;;
initial_div:
  BLT.S LR7 {{cr.full}}.H channel_pair ;;
  DEC LR7 64 ; INC LR3 1 ; B initial_div ;;
  channel_pair:
 LD.MULT R0 LR3 {{cr.in0}} ;;
 {{digit('VE LR0 LR7')}} ;;
 {{digit('VE LR0 LR7')}} ; DEC LR14 1 ;;
 BEQ LR14 CR0 next_tap ;;
  {{step('LR3', (in0_d1 + 63) // 64)}}
 B channel_pair ;;
 {% else %}
 {% if row_address %}SET LR3 LR10 ; SET LR7 CR0 ; SET LR14 {{cr.channels}}.L ;;{% else %}
 SET LR3 CR0 ; SET LR7 LR10 ; SET LR14 {{cr.channels}}.L ;;
 {% if cin >= 128 %}
 SET LR8 CR0 ;;
 {{step('LR8', 1280)}}
 input_div_bulk:
 BLT.S LR7 LR8 input_div ;;
 SUB LR7 LR7 LR8 ; INC LR3 10 ; B input_div_bulk ;;
 {% endif %}
 input_div:
 BLT.S LR7 {{cr.full}}.H load_channel_row ;;
 DEC LR7 128 ; INC LR3 1 ; B input_div ;;
 {% endif %}
load_channel_row:
 LD.MULT R0 LR3 {{cr.in0}} ;;
channel:
 {% if cin % 4 == 0 %}
 {% for i in range(4) %}
 {{digit('VE LR0 LR7')}} ;;
 {{digit('VE LR0 LR7')}} ; INC LR7 1 ;;
 {% endfor %}
 DEC LR14 4 ;;
 {% else %}
 {{digit('VE LR0 LR7')}} ;;
 {{digit('VE LR0 LR7')}} ; INC LR7 1 ; DEC LR14 1 ;;
 {% endif %}
 BEQ LR14 CR0 next_tap ;;
 BLT.S LR7 {{cr.full}}.H channel ;;
 SET LR7 CR0 ; INC LR3 1 ; B load_channel_row ;;
 {% endif %}
 {% if padding %}
 B next_tap ;;
skip:
  ADD LR1 LR1 {{cr.channels}}.H ;;
 {% endif %}
next_tap:
 {{step('LR10', pixel_rows)}}
 INC LR12 1 ; INC LR13 1 ;;
 {% if kw > 1 %}BLT.S LR13 {{cr.taps}}.L tap_x ;;{% endif %}
 ADD LR6 LR6 {{cr.row_steps}}.L ; INC LR11 1 ; INC LR9 1 ;;
 {% if kh > 1 %}BLT.S LR9 {{cr.taps}}.H tap_y ;;{% endif %}
 {% endif %}
 {% if unroll and padding %}store_block:{% endif %}
 {% if cout > 128 and cout % 128 %}
 BEQ LR1 {{cr.weights_end}} last ;;
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; B stored ;;
last:
 {% endif %}
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
 {% if cout > 128 and cout % 128 %}stored:{% endif %}
 INC LR2 1 {% if depthwise %}; INC LR8 1{% endif %} ; BLT.S LR1 {{cr.weights_end}} block ;;
 ADD LR15 LR15 {{cr.row_steps}}.H ; INC LR4 {{stride}} ;;
 BLT.S LR4 {{cr.limits}}.L pixel ;;
 {% if planar %}
 SUB LR15 LR15 LR4 ;;
 {% for i in range(stride) %}ADD LR15 LR15 {{cr.row_steps}}.L ;;{% endfor %}
 SET LR4 CR0 ; INC LR5 {{stride}} ;;
 {% elif not depthwise %}
 {% for i in range(stride) %}{% endfor %}
 SET LR3 CR0 ; SET LR7 LR4 ;;
 rewind_x:
 BEQ LR7 CR0 rewound_x ;;
 {{step('LR15', -pixel_rows)}}
 DEC LR7 1 ; B rewind_x ;;
 rewound_x:
 {% for i in range(stride) %}ADD LR15 LR15 {{cr.row_steps}}.L ;;{% endfor %}
 SET LR4 CR0 ; INC LR5 {{stride}} ;;
 {% else %}
 SET LR4 CR0 ; INC LR5 {{stride}} ; ADD LR15 LR15 {{cr.wrap}} ;;
 {% endif %}
 BLT.S LR5 {{cr.limits}}.H pixel ;;
 HALT ;;
