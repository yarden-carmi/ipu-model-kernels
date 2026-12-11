{# Output-ordered traversal; source rows are interleaved by channel. #}
{% set h = in0_d2 %}
{% set w = in0_d3 %}
{% set c = in0_d1 %}
{% set t = (h + 127) // 128 %}
{% macro reshape_row(slot) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR6 {{ cr.idxlo }} ; SET LR7 {{ cr.idxhi }} ; SET LR8 {{ cr.idxlo }} ;;
    SET LR9 {{ cr.idxhi }} ;;
    {% if slot %}ADDBI LRD8 {{ h }} ;;{% endif %}
    {% for j in range((h + 7) // 8) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 0 ;;
    ADDBI LRD6 8 ; ADDBI LRD8 8 ;;
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ;;
    INC LR12 128 ;;
batch:
    SET LR3 CR0 ; SET LR5 LR10 ;;
channel:
    SET LR1 LR5 ; SET LR4 CR0 ;;
width:
{% if h < 128 and h % 8 == 0 %}
    {{ reshape_row(0) }}
    INC LR1 {{ c * t }} ;;
    {{ reshape_row(1) }}
    INC LR1 {{ c * t }} ; LD.MULT R1 LR2 {{ cr.operand }} ;;
    MULT.VE LR12 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tile_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR4 2 ;;
    INC LR2 1 ; BLT.S LR4 {{ cr.width }} width ;;
{% else %}
    {% for s in range(2) %}
    {% for k in range(t) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR2 {{ cr.operand }} ; INC LR1 1 ; SET LR13 LR2 ;;
    MULT.VE LR12 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tile_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR2 1 ;;
    {% endfor %}
    INC LR1 {{ (c - 1) * t }} ;;
    {% endfor %}
    INC LR4 2 ;;
    BLT.S LR4 {{ cr.width }} width ;;
{% endif %}
    INC LR5 {{ t }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.channel_count }} channel ;;
    ADD LR10 LR10 {{ cr.batch_stride }} ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.batch_count }} batch ;;
    HALT ;;
