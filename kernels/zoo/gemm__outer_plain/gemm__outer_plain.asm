{% macro dot_chunk() %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.full }}.L ;;
{% endmacro %}
{% macro pixel(tag) %}
    SET LR9 CR0 ; SET LR14 {{ cr.bias_rows }} ; SET LR10 CR0 ;;
    DEC LR9 1 ; DEC LR14 1 ;;
channel_{{ tag }}:
    LD.MULT.CYCLIC LR9 {{ cr.w }} LR0 ; INC LR9 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR1 {{ cr.one }}.L ; LD.MULT.CYCLIC LR9 {{ cr.w }} LR0 ; INC LR9 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.one }}.L ; SET LR2 LR3 ; SET LR4 LR14 ;;
{% for chunk in range((k + 127) // 128) %}
    {{ dot_chunk() }}
{% endfor %}
    ADD LR14 LR14 {{ cr.weight_step }} ; INC LR10 1 ; INC LR1 1 ;;
    BLT.S LR1 LR6 no_store_{{ tag }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR1 CR0 ;;
no_store_{{ tag }}:
    BLT.S LR10 LR8 channel_{{ tag }} ;;
    ADD LR3 LR3 {{ cr.chunks }} ;;
{% endmacro %}
    SET LR5 CR0 ; SET LR3 CR0 ; SET LR11 CR0 ;;
    DEC LR5 1 ; DEC LR3 1 ; SET LR0 CR0 ;;
row:
    SET LR12 CR0 ;;
pair:
    SET LR1 CR0 ;;
    {{ pixel('a') }}
{% if n > 64 %}
{% if n % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endif %}
    INC LR12 1 ;;
    BLT.S LR12 {{ cr.width }} pair ;;
    B row_done ;;
{% else %}
{% if out0_d3 % 2 %}
    INC LR12 1 ;;
    BEQ LR12 {{ cr.width }} odd_last ;;
{% else %}
    INC LR12 1 ;;
{% endif %}
    {{ pixel('b') }}
{% if (2 * n) % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endif %}
    BLT.S LR12 {{ cr.width }} pair ;;
    B row_done ;;
{% if out0_d3 % 2 %}
odd_last:
{% if n % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.odd_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endif %}
{% for unused in range((2*n + 127)//128 - (n + 127)//128) %}
    SET LR1 CR0 ; MULT.RC.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endfor %}
{% endif %}
{% endif %}
row_done:
    INC LR11 1 ;;
    BLT.S LR11 {{ cr.height }} row ;;
    HALT ;;
