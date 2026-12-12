// Match the output packing at the input to avoid an element-wise transpose.
// Quantized sign branches preserve small values; R_ACC cannot feed MULT.
{% macro row(ds, step='') %}
    MULT.RC.VE LR10 {{ cr.scale_up }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    MULT.EE LR10 {{ cr.neg_hi }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.floor_scalar }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work2 }} LR0 ;;
    MULT.RC.VE LR10 {{ cr.scale_up }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE relu {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ; LD.MULT R0 LR0 {{ cr.work2 }} ;;
    MULT.EE LR10 {{ cr.lower }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.floor_scalar }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.scale_down }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR10 {{ step }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR10 CR0 ; SET LR9 CR0 ; DEC LR3 1 ;;
    INC LR10 128 ; LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
{% for i in range(1, 5) %}
    INC LR0 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
{% endfor %}
    SET LR0 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR10 ;;
    LD.MULT R1 LR0 {{ cr.work }} ;;
channel:
{% if in0_d2 // 4 %}
    SET LR8 CR0 ;;
group:
{% for i in range((4 * in0_d3 + 127) // 128) %}
    {{ row(cr.packed_tail ~ '.L' if loop.last else cr.one_full ~ '.L', '; INC LR8 1 ; BLT.S LR8 LR13 group' if loop.last else '') }}
{% endfor %}
{% endif %}
{% if in0_d2 % 4 %}
{% for i in range((4 * in0_d3 + 127) // 128) %}
    {{ row(cr.active_full ~ '.H' if i >= ((in0_d2 % 4) * in0_d3 + 127) // 128 else (cr.packed_tail ~ '.H' if i == (((in0_d2 % 4) * in0_d3 + 127) // 128 - 1) else cr.one_full ~ '.L')) }}
{% endfor %}
{% endif %}
    INC LR9 1 ; BLT.S LR9 LR15 channel ;;
    HALT ;;
