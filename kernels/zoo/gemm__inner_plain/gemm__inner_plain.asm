    SET LR0 CR0 ; SET LR11 CR0 ; SET LR10 CR0 ;;
    INC LR11 128 ; DEC LR10 1 ; LD.MULT.CYCLIC LR0 {{ cr.w }} LR11 ; SET LR1 CR0 ;;
    SET LR13 {{ cr.d0m1 }} ;;
batch:
    SET LR6 CR1 ; SET LR9 CR0 ;;
channel:
    SET LR8 CR0 ; SET LR2 LR1 ;;
tile:
    SET LR7 LR6 ; LD.MULT R0 LR7 {{ cr.w }} ; SET LR12 {{ cr.full_limit }} ;;
    BNE LR8 {{ cr.tilelimit }} seed ;;
    SET LR12 {{ cr.taillimit }} ;;
seed:
    MULT.RC.VE LR11 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR3 CR0 ; SET LR4 LR2 ;;
row:
{% if (k + 127) // 128 <= 32 %}
    SET LR7 LR6 ;;
    INC LR7 1 ; LD.MULT R0 LR7 {{ cr.w }} ;;
{% macro dot_chunk(c) %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; INC LR4 1{% if c + 1 < (k + 127) // 128 %} ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.w }}{% endif %} ;;
{% endmacro %}
{% for c in range((k + 127) // 128) %}
    {{ dot_chunk(c) }}
{% endfor %}
{% else %}
    SET LR7 LR6 ; SET LR5 CR0 ;;
chunk:
    INC LR7 1 ; LD.MULT R0 LR7 {{ cr.w }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; INC LR5 1 ; INC LR4 1 ; BLT.S LR5 LR15 chunk ;;
{% endif %}
    INC LR3 1 ; BLT.S LR3 LR12 row ;;
    BNE LR8 {{ cr.tilelimit }} store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; B stored ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
stored:
    SET LR2 LR4 ; INC LR8 1 ; BLT.S LR8 {{ cr.tilelimit }} tile ;;
    INC LR6 1 ;;
    ADD LR6 LR6 LR14 ; INC LR9 1 ; BLT.S LR9 {{ cr.nm1 }} channel ;;
    ADD LR1 LR1 {{ cr.batchrows }} ; DEC LR13 1 ; BNE LR13 CR0 batch ;;
    HALT ;;
