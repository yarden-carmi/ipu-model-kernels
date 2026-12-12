// kept isa:scratch-roundtrip: MULT cannot read R_ACC; separate sign branches and scaling preserve extreme values.
// Split the signs before comparison, so extreme rows do not erase the bounds.
{% macro row(ds, last) %}
    MULT.RC.VE LR10 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu {{ cr.active_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    MULT.EE LR10 {{ cr.neg_hi }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.floor_scalar }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.L {{ cr.qf_in0 }}.L {{ cr.work2 }} LR0 ;;
    MULT.RC.VE LR10 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE relu {{ cr.active_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ; LD.MULT R0 LR0 {{ cr.work2 }} ;;
    MULT.EE LR10 {{ cr.lower }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.floor_scalar }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.scale_down }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR10 {% if last %}; BLT.S LR2 LR6 pixel{% endif %} ;;
{% endmacro %}
    LD.LUT 0 {{ cr.lut_exp2 }} LR7 ;;
{% for i in range(1, 5) %}
    INC LR7 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR7 ;;
{% endfor %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.active_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR10 ; DEC LR3 1 ;;
    LD.MULT R1 LR0 {{ cr.work }} ;;
pixel:
{% for group in range((out0_d1 + 127) // 128) %}
    {{ row(cr.tail ~ '.L' if loop.last else cr.active_full ~ '.L', loop.last) }}
{% endfor %}
    HALT ;;
