{% macro maxrow(t) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    INC LR1 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR2 ; MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ;;
    MULT.RC.VE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR1 1 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    MULT.RC.VE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} {{ t }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR2 CR0 ; SET LR3 CR1 ; SET LR6 CR1 ;;
    INC LR2 128 ; SET LR7 CR0 ;;
    SET LR4 LR2 ; INC LR7 2 ;;
    INC LR4 1 ;;
loop:
    {{ maxrow('LR0') }}
    {{ maxrow('LR6') }}
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 on off LR0 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR6 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 on off LR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    SET LR8 {{ cr.indiceslo }} ; SET LR9 {{ cr.indiceshi }} ;;
    SET LR10 LR8 ; SET LR11 LR9 ;;
    ADDBI LRD10 {{ w // 2 }} ;;
{% for i in range((w // 2 + 7) // 8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 {{ 4 if loop.last and (w // 2) % 8 == 4 else 0 }}{% if i %} ; ADDBI LRD8 {{ 4 if loop.last and (w // 2) % 8 == 4 else 8 }} ; ADDBI LRD10 {{ 4 if loop.last and (w // 2) % 8 == 4 else 8 }}{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.rows }} loop ;;
    HALT ;;
