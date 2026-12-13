    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
{% for i in range(1, 5) %}
    INC LR0 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
{% endfor %}
    SET LR0 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.work }} ;;
    DEC LR2 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% macro chunk(ds, flow) %}
    MULT.VE LR0 {{ cr.scale_up_clamp }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu {{ cr.active_full }}.H {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    MULT.EE LR10 {{ cr.neg_hi }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.work }} LR10 ;;
    MULT.RC.VE LR10 {{ cr.floor_scalar }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.H {{ cr.qf_in0 }}.L {{ cr.work2 }} LR0 ;;
    MULT.VE LR0 {{ cr.scale_up_clamp }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE relu {{ cr.active_full }}.H {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ; LD.MULT R0 LR0 {{ cr.work2 }} ;;
    MULT.EE LR10 {{ cr.lower }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.work }} LR10 ;;
    MULT.RC.VE LR10 {{ cr.floor_scalar }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.H {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR10 ; INC LR1 1 ;;
    MULT.RC.VE LR10 {{ cr.scale_down_clamp }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; {{ flow }} ;;
{% endmacro %}
{% if (in0_d2 * 4) % 128 == 0 %}
row:
    {{ chunk(cr.active_full ~ '.H', 'BLT.S LR1 LR15 row') }}
{% elif in0_d2 * 4 <= 128 %}
row:
    {{ chunk(cr.tail ~ '.L', 'BLT.S LR1 LR15 row') }}
{% else %}
    SET LR3 CR0 ;;
full_row:
    {{ chunk(cr.active_full ~ '.H', 'INC LR3 1 ; BLT.S LR3 LR14 full_row') }}
    SET LR3 CR0 ;;
    {{ chunk(cr.tail ~ '.L', 'BLT.S LR1 LR15 full_row') }}
{% endif %}
    HALT ;;
