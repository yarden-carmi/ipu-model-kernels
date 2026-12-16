{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set chunks = (cin + 127) // 128 %}
{% set depthwise = false %}
{% set planar = false %}
{% set packed = false %}
{% set paired = packed and h*w % 128 == 64 and cin % 2 == 0 %}
{% set pixel_rows = chunks %}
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
 {{digit('VE LR0 CR1')}} ;;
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
 {{digit('VV LR0 R0')}} ;;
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
 BLT.S LR7 {{cr.full}}.H channel_setup ;;
 DEC LR7 128 ; INC LR3 1 ; B initial_div ;;
 channel_setup:
 DEC LR14 1 ;;
 channel:
 LD.MULT R0 LR3 {{cr.in0}} ;;
 {{digit('VE LR0 LR7')}} ;;
 {{digit('VE LR0 LR7')}} ; DEC LR14 1 ; ADD LR3 LR3 {{cr.wrap}} ; BNE LR14 CR0 channel ;;
 {% if padding %}B next_tap ;;{% endif %}
 {% else %}
 SET LR3 CR0 ; SET LR7 LR11 ; SET LR14 LR12 ;;
 {% set ns = namespace(n=(in0_d2 + 127) // 128) %}
 {% for bit in range(12) %}
 {% if ns.n % 2 %}ADD LR3 LR3 LR14 ;;{% endif %}
 {% set ns.n = ns.n // 2 %}
 {% if ns.n %}ADD LR14 LR14 LR14 ;;{% endif %}
 {% endfor %}
 input_y_address:
 BLT.S LR7 {{cr.full}}.H input_address_done ;;
 DEC LR7 128 ; INC LR3 1 ; B input_y_address ;;
 input_address_done:
 {% if cin <= 8 %}
 {% for c in range(cin) %}
 LD.MULT R0 LR3 {{cr.in0}} ;;
 {{digit('VE LR0 LR7')}} ;;
 {{digit('VE LR0 LR7')}} ;;
 {{digit('VE LR0 LR7')}} ;;
 {% if not loop.last %}{{step('LR3', in0_d3 * ((in0_d2 + 127) // 128))}}{% endif %}
 {% endfor %}
 B next_tap ;;
 {% else %}
 SET LR14 {{cr.channels}}.L ;;
 input_channel:
 LD.MULT R0 LR3 {{cr.in0}} ;;
 channel:
 {{digit('VE LR0 LR7')}} ;;
 {{digit('VE LR0 LR7')}} ;;
 {{digit('VE LR0 LR7')}} ; DEC LR14 1 ;;
 BEQ LR14 CR0 next_tap ;;
 {{step('LR3', in0_d3 * ((in0_d2 + 127) // 128))}}
 B input_channel ;;
 {% endif %}
 {% endif %}
 {% if padding %}
 {% if depthwise %}B next_tap ;;{% endif %}
skip:
 ADD LR1 LR1 {{cr.channels}}.H ;;
 {% endif %}
next_tap:
 INC LR10 {{pixel_rows}} ; INC LR12 1 ; INC LR13 1 ;;
 {% if kw > 1 %}BLT.S LR13 {{cr.taps}}.L tap_x ;;{% endif %}
 ADD LR6 LR6 {{cr.row_steps}}.L ; INC LR11 1 ; INC LR9 1 ;;
 {% if kh > 1 %}BLT.S LR9 {{cr.taps}}.H tap_y ;;{% endif %}
 {% endif %}
 {% if unroll and padding %}store_block:{% endif %}
 ACTIVATE.QUANTIZE identity {{full}} {{cr.qf_out0}}.L {{cr.temp}} LR2 ;;
 LD.MULT R0 LR2 {{cr.temp}} ;;
 MULT.VE LR0 CR1 0 LR0 {{full}} {{cr.qf_out0}}.L ; ACC.SUB ; INC LR2 1 ;;
 ACTIVATE.QUANTIZE identity {{full}} {{cr.qf_out0}}.L {{cr.temp}} LR2 ;;
 LD.MULT R0 LR2 {{cr.temp}} ;;
 MULT.VE LR0 CR1 0 LR0 {{full}} {{cr.qf_out0}}.L ; ACC.SUB ; INC LR2 1 ;;
 ACTIVATE.QUANTIZE identity {{full}} {{cr.qf_out0}}.L {{cr.temp}} LR2 ;;
 LD.MULT R0 LR2 {{cr.temp}} ;;
 MULT.VE LR0 CR1 0 LR0 {{full}} {{cr.qf_out0}}.L ; ACC.SUB ; INC LR2 1 ;;
 ACTIVATE.QUANTIZE identity {{full}} {{cr.qf_out0}}.L {{cr.temp}} LR2 ;;
 INC LR2 1 {% if depthwise %}; INC LR8 1{% endif %} ; BLT.S LR1 {{cr.weights_end}} block ;;
 ADD LR15 LR15 {{cr.row_steps}}.H ; INC LR4 {{stride}} ;;
 BLT.S LR4 {{cr.limits}}.L pixel ;;
 {% if planar %}
 SUB LR15 LR15 LR4 ;;
 {% for i in range(stride) %}ADD LR15 LR15 {{cr.row_steps}}.L ;;{% endfor %}
 SET LR4 CR0 ; INC LR5 {{stride}} ;;
 {% else %}
 SET LR4 CR0 ; INC LR5 {{stride}} ; ADD LR15 LR15 {{cr.wrap}} ;;
 {% endif %}
 BLT.S LR5 {{cr.limits}}.H pixel ;;
 SET LR2 CR0 ; SET LR4 CR0 ; SET LR11 CR0 ;;
 SET LR12 CR0 ;;
 {{step('LR12', cout)}}
transpose_channel:
 SET LR10 LR11 ; SET LR8 CR0 ;;
 {{step('LR8', out0_d2)}}
transpose_x:
 SET LR3 LR10 ; SET LR7 CR0 ; SET LR5 CR0 ;;
 SET LR6 CR0 ;;
 {{step('LR7', out0_d3)}}
 INC LR6 128 ;;
 MULT.EE LR0 CR0 0 LR0 {{full}} {{cr.qf_out0}}.L ; ACC.ADD.FIRST ;;
transpose_y:
 LD.MULT R0 LR3 {{cr.temp}} ;;
 MULT.EE LR4 CR1 0 LR0 {{full}} {{cr.qf_out0}}.L ; AGG.SUM.FIRST LR5 {{cr.full}}.H ; DEC LR6 1 ; INC LR3 1 ;;
 LD.MULT R0 LR3 {{cr.temp}} ;;
 MULT.EE LR4 CR1 0 LR0 {{full}} {{cr.qf_out0}}.L ; AGG.SUM LR5 {{cr.full}}.H ; INC LR3 1 ;;
 LD.MULT R0 LR3 {{cr.temp}} ;;
 MULT.EE LR4 CR1 0 LR0 {{full}} {{cr.qf_out0}}.L ; AGG.SUM LR5 {{cr.full}}.H ; INC LR3 1 ;;
 LD.MULT R0 LR3 {{cr.temp}} ;;
 MULT.EE LR4 CR1 0 LR0 {{full}} {{cr.qf_out0}}.L ; AGG.SUM LR5 {{cr.full}}.H ;;
 INC LR5 1 ; DEC LR7 1 ;;
 {{step('LR3', 4 * ((cout+127)//128) - 3)}}
 BNE LR6 CR0 no_flush ;;
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; SET LR5 CR0 ; INC LR6 128 ;;
 MULT.EE LR0 CR0 0 LR0 {{full}} {{cr.qf_out0}}.L ; ACC.ADD.FIRST ; INC LR2 1 ;;
no_flush:
 BNE LR7 CR0 transpose_y ;;
 BEQ LR5 CR0 group_flushed ;;
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
 INC LR2 1 ;;
group_flushed:
 {{step('LR10', 4 * out0_d3 * ((cout+127)//128))}}
 DEC LR8 1 ;;
 BNE LR8 CR0 transpose_x ;;
 INC LR4 1 ; DEC LR12 1 ;;
 BEQ LR12 CR0 transpose_done ;;
 DEC LR4 128 ;;
 BLT.S LR4 CR0 restore_channel ;;
 SET LR4 CR0 ; INC LR11 4 ; B transpose_channel ;;
restore_channel:
 INC LR4 128 ; B transpose_channel ;;
transpose_done:
 HALT ;;
