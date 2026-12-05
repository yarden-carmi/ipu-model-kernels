{% set pack = [4, 128 // in0_d3] | min %}
{% set rowcount = (in0_d2 + pack - 1) // pack %}
{% set ob = (out0_d1 + 127) // 128 %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
 {{ 'INC' if value > 0 else 'DEC' }} {{reg}} {{[255, (value | abs) - n] | min}} ;;
{% endfor %}
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 {{offset('LR2', -padding)}}
y_loop:
 SET LR3 CR0 ; SET LR10 CR0 ;;
 {{offset('LR3', -padding)}}
x_loop:
 SET LR5 CR0 ;;
{% for b in range(ob) %}
 LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
 INC LR5 1 ;;
 LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ;;
 INC LR5 1 ;;
 SET LR6 LR2 ; SET LR11 CR0 ;;
ky_{{b}}:
 SET LR7 LR3 ; SET LR13 CR0 ;;
kx_{{b}}:
 BLT.S LR6 CR0 skip_{{b}} ;;
 BGE.S LR6 {{cr.height}} skip_{{b}} ;;
 BLT.S LR7 CR0 skip_{{b}} ;;
 BGE.S LR7 {{cr.width}} skip_{{b}} ;;
 SET LR9 CR0 ; SET LR15 LR6 ;;
div_{{b}}:
 SET LR8 CR0 ;;
 INC LR8 {{pack}} ;;
 BLT.S LR15 LR8 div_done_{{b}} ;;
 DEC LR15 {{pack}} ; INC LR9 1 ; B div_{{b}} ;;
div_done_{{b}}:
 SET LR8 CR0 ;;
lane_{{b}}:
 BEQ LR15 CR0 lane_done_{{b}} ;;
 {{offset('LR8', in0_d3)}}
 DEC LR15 1 ; B lane_{{b}} ;;
lane_done_{{b}}:
 ADD LR15 LR8 LR7 ; SET LR14 CR0 ;;
 SET LR8 CR0 ;;
 LD.MULT.CYCLIC LR5 {{cr.weights}} LR14 ;;
ic_{{b}}:
 LD.MULT R0 LR9 {{cr.in0}} ;;
 MULT.RC.VE LR14 LR15 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR14 ;;
 MULT.RC.VE LR14 LR15 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR5 1 ; ADD LR9 LR9 {{cr.rowcount}} ; INC LR8 1 ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR14 ; BLT.S LR8 {{cr.channels}} ic_{{b}} ;;
 B tap_end_{{b}} ;;
skip_{{b}}:
 {{offset('LR5', 2 * in0_d1)}}
tap_end_{{b}}:
 INC LR7 1 ; INC LR13 1 ;;
 BLT.S LR13 {{cr.kw}} kx_{{b}} ;;
 INC LR6 1 ; INC LR11 1 ;;
 BLT.S LR11 {{cr.kh}} ky_{{b}} ;;
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail if b == ob - 1 else cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
 INC LR1 1 ;;
{% endfor %}
 INC LR10 1 ; {{offset('LR3', stride)}}
 SET LR15 CR0 ;;
 {{offset('LR15', out0_d3)}}
 BLT.S LR10 LR15 x_loop ;;
 {{offset('LR2', stride)}}
 SET LR15 CR0 ;;
 {{offset('LR15', out0_d2 * stride - padding)}}
 BLT.S LR2 LR15 y_loop ;;
 HALT ;;
