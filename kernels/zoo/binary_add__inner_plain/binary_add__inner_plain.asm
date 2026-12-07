    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    DEC LR5 1 ; SET LR10 {{ cr.lane_limit }} ;;
    DEC LR10 2 ;;
{% macro gather_chunk(caller_id) %}
    SET LR3 LR2 ; SET LR4 CR0 ;;
    DEC LR4 1 ; LD.MULT R0 LR3 {{ cr.in1 }} ;;
gather_{{ caller_id }}:
    MULT.EE LR1 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ; ADD LR3 LR3 {{ cr.blocks }} ; LD.MULT R0 LR3 {{ cr.in1 }} ; BLT.S LR4 LR10 gather_{{ caller_id }} ;;
    MULT.EE LR1 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ; INC LR5 1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR8 1 ; ADD LR2 LR2 {{ cr.chunkstep }} ;;
{% endmacro %}
outer:
    SET LR2 LR7 ; SET LR6 CR0 ;;
{% if out0_d2 // 128 <= 32 %}
{% for i in range(out0_d2 // 128) %}
    {{ gather_chunk(i) }}
{% endfor %}
{% else %}
chunk:
    SET LR3 LR2 ; SET LR4 CR0 ;;
    DEC LR4 1 ; LD.MULT R0 LR3 {{ cr.in1 }} ;;
gather:
    MULT.EE LR1 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ; ADD LR3 LR3 {{ cr.blocks }} ; LD.MULT R0 LR3 {{ cr.in1 }} ; BLT.S LR4 LR10 gather ;;
    MULT.EE LR1 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ; INC LR5 1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR8 1 ; INC LR6 1 ; ADD LR2 LR2 {{ cr.chunkstep }} ;;
    BLT.S LR6 {{ cr.chunks }} chunk ;;
{% endif %}
    BEQ LR1 {{ cr.lane_limit }} nextblock ;;
    INC LR1 1 ; B check ;;
nextblock:
    SET LR1 CR0 ; INC LR7 1 ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.blocks }} check ;;
    SET LR9 CR0 ; ADD LR7 LR7 {{ cr.batchjump }} ;;
check:
    BLT.S LR8 {{ cr.rows }} outer ;;
    HALT ;;
