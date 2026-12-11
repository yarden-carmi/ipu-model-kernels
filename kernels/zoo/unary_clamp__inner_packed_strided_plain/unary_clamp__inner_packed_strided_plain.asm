// The quantized intermediate rows preserve tiny values' signs across the
// two nonlinear branches; R_ACC cannot be used directly as a MULT operand.
// The final reload must follow its store before the scale-down multiply;
// combining these words reads the old scratch row, not the new result. The
// reload is consequently the unavoidable non-MULT word in the hot loop.
{% macro compute(ds=cr.active_full ~ '.L') %}
    MULT.RC.VE LR5 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu {{ cr.active_full }}.H {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    MULT.EE LR5 {{ cr.neg_hi }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.floor_scalar }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.H {{ cr.qf_in0 }}.L {{ cr.work2 }} LR0 ;;
    MULT.RC.VE LR5 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE relu {{ cr.active_full }}.H {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ; LD.MULT R0 LR0 {{ cr.work2 }} ;;
    MULT.EE LR5 {{ cr.lower }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.floor_scalar }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.H {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.scale_down }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3
{% endmacro %}
    LD.LUT 0 {{ cr.lut_exp2 }} LR7 ;;
{% for i in range(1, 5) %}
    INC LR7 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR7 ;;
{% endfor %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR10 ;;
    LD.MULT R1 LR0 {{ cr.work }} ; DEC LR3 1 ; SET LR5 LR10 ;;
group:
{% if (out0_d3 * out0_d2) % 128 == 64 %}
    SET LR4 LR0 ; SET LR5 LR10 ;;
even_inner:
    {{ compute() }} ; INC LR2 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR10 ; INC LR4 1 ; BLT.S LR4 LR1 even_inner ;;
    {{ compute(cr.tail ~ '.L') }} ; INC LR3 1 ; SET LR5 LR8 ;;
    SET LR4 LR0 ;;
odd_inner:
    SET LR11 LR2 ;;
    INC LR11 1 ; LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR9 ;;
    {{ compute() }} ; INC LR2 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR10 ; INC LR4 1 ; BLT.S LR4 LR1 odd_inner ;;
    {{ compute(cr.tail ~ '.L') }} ; INC LR2 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR10 ; BLT.S LR3 LR6 group ;;
{% else %}
{% if (out0_d3 * out0_d2) % 128 == 0 %}
    {{ compute() }} ; INC LR2 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR10 ; BLT.S LR2 LR6 group ;;
{% else %}
{% if (out0_d3 * out0_d2 + 127) // 128 > 1 %}
    SET LR4 LR0 ;;
inner:
    {{ compute() }} ; INC LR2 1 ; INC LR3 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR10 ; BLT.S LR4 LR1 inner ;;
{% endif %}
    {{ compute(cr.tail ~ '.L') }} ; INC LR2 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR10 ; BLT.S LR2 LR6 group ;;
{% endif %}
{% endif %}
    HALT ;;
