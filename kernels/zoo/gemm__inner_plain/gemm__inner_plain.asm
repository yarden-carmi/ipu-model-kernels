{# Compute a row at a time, aggregating each feature into its output lane. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ;;
row:
    SET LR4 CR0 ; SET LR5 {{ cr.n }} ; SET LR6 CR0 ;;
    DEC LR4 1 ;;
chunk:
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
feature:
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
{% if (k + 127) // 128 <= 32 %}
    SET LR7 LR2 ;;
    DEC LR7 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
{% for piece in range((k + 127) // 128) %}
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.valid }}.L ; LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.valid }}.L{% if not loop.last %} ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0{% endif %} ;;
{% endfor %}
{% else %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ;;
    SET LR7 LR2 ; SET LR8 {{ cr.pieces }} ;;
piece:
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.valid }}.L ; LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.valid }}.L ; INC LR7 1 ; DEC LR8 1 ; BNE LR8 CR1 piece ;;
{% endif %}
    INC LR6 1 ; DEC LR5 1 ; BEQ LR5 CR1 last_chunk ;;
    {% if n > 128 %}
    SET LR9 CR0 ;;
    INC LR9 128 ;;
    BLT.S LR6 LR9 feature ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR6 CR0 ; B chunk ;;
    {% else %}
    B feature ;;
    {% endif %}
last_chunk:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ntail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    ADD LR2 LR2 {{ cr.pieces }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.rows }} row ;;
    HALT ;;
