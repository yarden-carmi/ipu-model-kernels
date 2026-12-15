// Clamp: in0 lanes=d3 rows=[1,0,2] pad to 256; out0 lanes=d3 rows=[0,2,1] pad to 256.
// Walk input groups sequentially (b=d1 outer, a=d0, c=d2 inner); output pointer
// jumps by the out0 row-order steps at group boundaries. Clamp macro from the
// accepted packed kernel: scale up, max against -hi*huge, floor, negate, max lo.
{% set cdata = (in0_d3 + 127) // 128 %}
{% set ctot = (in0_d3 + ((-in0_d3) % 256)) // 128 %}
{% macro compute(ds) %}
    MULT.RC.VE LR10 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu {{ cr.active_full }}.H {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    MULT.EE LR10 {{ cr.neg_hi_scaled }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.floor_scalar }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.H {{ cr.qf_in0 }}.L {{ cr.work2 }} LR0 ;;
    MULT.RC.VE LR10 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE relu {{ cr.active_full }}.H {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ; LD.MULT R0 LR0 {{ cr.work2 }} ;;
    MULT.EE LR10 {{ cr.lower_scaled }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.floor_scalar }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.H {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.scale_down }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR2 1 ; INC LR5 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR10 ;;
{% endmacro %}
{% macro padstore() %}
    {{ compute(cr.tail ~ '.H') }}
{% endmacro %}
    SET LR10 CR0 ; SET LR0 CR0 ; SET LR5 CR0 ;;
    INC LR10 128 ; LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
{% for i in range(1, 5) %}
    INC LR0 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
{% endfor %}
    SET LR0 CR0 ; DEC LR12 1 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.active_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.active_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.work }} ; SET LR2 CR0 ; SET LR3 CR0 ; DEC LR5 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR10 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
c_loop:
{% if in0_d1 < 32 %}
    BLT.S LR7 LR14 full_row ;;
{% if (in0_d1 * in0_d3) % 128 %}
    BLT.S LR7 LR9 tail_row ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR2 1 ; INC LR5 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR10 ;;
    B next_row ;;
{% if (in0_d1 * in0_d3) % 128 %}
tail_row:
    {{ compute(cr.tail ~ '.L') }}
    B next_row ;;
{% endif %}
full_row:
{% endif %}
    {{ compute(cr.active_full ~ '.L') }}
{% if in0_d1 < 32 %}
next_row:
    INC LR7 1 ;;
    BLT.S LR7 LR13 row_counted ;;
    SET LR7 CR0 ;;
row_counted:
{% endif %}
    INC LR6 1 ; BLT.S LR6 LR12 c_loop ;;
    HALT ;;
