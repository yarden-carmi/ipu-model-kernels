{% macro number(reg, value) %}
 SET {{reg}} CR0 ;;
 {% for bit in range(value.bit_length() - 1, -1, -1) %}
 {% if not loop.first %}ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
 {% if (value // 2**bit) % 2 %}INC {{reg}} 1 ;;{% endif %}
 {% endfor %}
{% endmacro %}
{% macro chunk(start, count, id) %}
 {# Gather the predicate column into output lanes. #}
 {{number('LR14', (in0_d2 + 127) // 128)}}
 SET LR5 LR12 ;;
 {% if start %}{{number('LR6', start * ((in0_d2 + 127) // 128))}} ADD LR5 LR5 LR6 ;;{% endif %}
 SET LR6 LR3 ; SET LR8 CR0 ;;
 {{number('LR9', 4)}}
 {{number('LR7', count)}}
gather_x_{{id}}:
 LD.MULT R0 LR5 {{cr.in0}} ;;
 MULT.EE LR6 {{cr.gain}} 0 LR15 {{cr.one}}.L {{cr.qf_in0}}.L ; ACC.SUB.FIRST ;;
 MULT.EE LR6 {{cr.gain}} 0 LR15 {{cr.one}}.L {{cr.qf_in0}}.L ; ACC.MAX ;;
 ACTIVATE.QUANTIZE relu6 {{cr.full}}.L {{cr.qf_in0}}.L {{cr.work}} LR9 ;;
 ADD LR5 LR5 LR14 ; INC LR8 1 ; INC LR9 1 ;;
 BLT.S LR8 LR7 gather_x_{{id}} ;;
 {{number('LR9', 4)}}
 SET LR8 CR0 ;;
gather_gate_{{id}}:
 LD.MULT R0 LR9 {{cr.work}} ;;
 MULT.EE LR15 CR1 0 LR15 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ;;
 INC LR8 1 ; INC LR9 1 ;;
 BLT.S LR8 LR7 gather_gate_{{id}} ;;
 ACTIVATE.QUANTIZE identity {{cr.tail if count < 128 else cr.full}}.L {{cr.qf_in0}}.L {{cr.work}} LR15 ;;
 {# The view interleaves groups of eight channels in the output's first dimension. #}
 SET LR13 LR4 ;;
 {% if start %}{{number('LR6', start // 8)}} ADD LR13 LR13 LR6 ;;{% endif %}
 {{number('LR14', 8 * in1_d2 * ((in1_d3 + 127) // 128))}}
 SET LR8 CR0 ; SET LR11 CR0 ;; DEC LR8 1 ;;
 {{number('LR7', count // 8 - 1)}}
gather_y_group_{{id}}:
 SET LR5 LR13 ; SET LR9 CR0 ;; DEC LR9 1 ;;
 LD.MULT R0 LR5 {{cr.in1}} ;;
 {{number('LR6', 5)}}
gather_y_{{id}}:
 MULT.EE LR10 CR1 0 LR15 {{cr.one}}.L {{cr.qf_in1}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; LD.MULT R0 LR5 {{cr.in1}} ; ADD LR5 LR5 LR14 ; INC LR8 1 ; INC LR9 1 ; BLT.S LR9 LR6 gather_y_{{id}} ;;
 MULT.EE LR10 CR1 0 LR15 {{cr.one}}.L {{cr.qf_in1}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ;;
 INC LR13 1 ; INC LR11 1 ; BLT.S LR11 LR7 gather_y_group_{{id}} ;;
 SET LR6 CR0 ;; INC LR6 1 ;;
 ACTIVATE.QUANTIZE identity {{cr.tail if count < 128 else cr.full}}.L {{cr.qf_in1}}.L {{cr.work}} LR6 ;;
 {# Nonzero predicate selects the folded constant. #}
 SET LR6 CR0 ;; INC LR6 2 ;;
 LD.MULT R0 LR15 {{cr.work}} ;;
 MULT.VE LR15 {{cr.sixth}} 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
 ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_in0}}.L {{cr.work}} LR6 ;;
 LD.MULT.CYCLIC LR6 {{cr.work}} LR15 ;;
 SET LR6 CR0 ;; INC LR6 1 ; LD.MULT R0 LR6 {{cr.work}} ;;
 MULT.RC.VV LR15 R0 0 LR15 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.SUB.FIRST ;;
 MULT.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ;;
 LD.MULT R0 LR1 {{cr.const0}} ;;
 MULT.RC.VV LR15 R0 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ;;
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail if count < 128 else cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
 INC LR1 1 ;;
{% endmacro %}
 SET LR15 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ; SET LR12 CR0 ; SET LR4 CR0 ;;
 SET LR10 CR0 ;;
row:
 {% for start in range(0, out0_d1, 128) %}
 {{chunk(start, [128, out0_d1 - start] | min, loop.index0)}}
 {% endfor %}
 INC LR2 1 ; INC LR3 1 ;;
 {{number('LR6', in1_d2 * ((in1_d3 + 127) // 128))}} ADD LR4 LR4 LR6 ;;
 {{number('LR6', 8 * in1_d2 * ((in1_d3 + 127) // 128))}}
 BLT.S LR4 LR6 no_channel_wrap ;;
 SET LR4 CR0 ; INC LR10 1 ;;
no_channel_wrap:
 {{number('LR6', 128)}} BLT.S LR3 LR6 no_lane_wrap ;;
 SET LR3 CR0 ; INC LR12 1 ;;
no_lane_wrap:
 {{number('LR6', out0_d2)}} BLT.S LR2 LR6 row ;;
 HALT ;;
