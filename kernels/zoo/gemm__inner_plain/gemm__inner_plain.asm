{% set chunks = (k + 127) // 128 %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 {{ cr.tiles }} ;;
pair:
    SET LR8 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% for channel in range(2) %}
{% if channel == 1 and n % 2 %}
    BEQ LR6 CR1 store_last ;;
{% endif %}
    SET LR2 CR0 ; SET LR10 {{ cr.pitch }} ;;
{% if chunks <= 32 %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% for chunk in range(chunks) %}
    LD.MULT R0 LR4 {{ cr.w }}{% if not loop.last %} ; INC LR2 1{% endif %} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.full }}.L ; INC LR4 1{% if not loop.last %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %} ;;
{% endfor %}
{% else %}
dot_{{ channel }}:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR4 {{ cr.w }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.full }}.L ; INC LR2 1 ; INC LR4 1 ; DEC LR10 1 ;;
    BNE LR10 CR0 dot_{{ channel }} ;;
{% endif %}
    INC LR8 1 ;;
{% endfor %}
{% if n % 2 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.pairds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; DEC LR6 1 ; B pair ;;
store_last:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; DEC LR6 1 ;;
    BNE LR6 CR0 pair ;;
    HALT ;;
