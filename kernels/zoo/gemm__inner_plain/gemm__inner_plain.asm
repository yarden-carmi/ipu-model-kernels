{# K-lane dot products gathered directly into the output's M lanes. #}
{% macro tile(count, label, ds) %}
    SET LR4 CR0 ; SET LR6 CR0 ;;
    INC LR6 {{ count - 1 }} ;;
{{ label }}_row:
    SET LR2 LR11 ; SET LR3 LR10 ; SET LR7 {{ cr.chunks }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
    LD.MULT R0 LR3 {{ cr.w }} ; INC LR3 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.full }}.L ; LD.MULT R0 LR3 {{ cr.w }} ; INC LR3 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full }}.L ; LD.MULT R0 LR3 {{ cr.w }} ; INC LR3 1 ;;
{% if (k + 127) // 128 <= 32 %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full }}.L{% if (k + 127) // 128 > 1 %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1{% endif %} ;;
{% for c in range(1, (k + 127) // 128) %}
    LD.MULT R0 LR3 {{ cr.w }} ; INC LR3 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full }}.L ; LD.MULT R0 LR3 {{ cr.w }} ; INC LR3 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full }}.L ; LD.MULT R0 LR3 {{ cr.w }} ; INC LR3 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full }}.L{% if c + 1 < (k + 127) // 128 %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1{% endif %} ;;
{% endfor %}
{% else %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full }}.L ; DEC LR7 1 ; BEQ LR7 CR1 {{ label }}_end_chunks ;;
{{ label }}_chunks:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
    LD.MULT R0 LR3 {{ cr.w }} ; INC LR3 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full }}.L ; LD.MULT R0 LR3 {{ cr.w }} ; INC LR3 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full }}.L ; LD.MULT R0 LR3 {{ cr.w }} ; INC LR3 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full }}.L ; DEC LR7 1 ; BNE LR7 CR1 {{ label }}_chunks ;;
{{ label }}_end_chunks:
{% endif %}
    SET LR11 LR2 ; INC LR4 1 ; BLT.S LR4 LR6 {{ label }}_row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR13 CR0 ;;
    DEC LR5 1 ; DEC LR13 1 ; SET LR12 {{ cr.batches }} ;;
batch:
    SET LR9 LR14 ; SET LR10 CR0 ;;
    DEC LR10 1 ;;
channel:
    SET LR11 LR13 ;;
{% if in0_d1 // 128 %}
    SET LR8 {{ cr.fulltiles }} ;;
full_tile:
    {{ tile(128, 'full', cr.full) }}
    DEC LR8 1 ; BNE LR8 CR1 full_tile ;;
{% endif %}
{% if in0_d1 % 128 %}
    {{ tile(in0_d1 % 128, 'tail', cr.tail) }}
{% endif %}
    SET LR10 LR3 ; DEC LR9 1 ; BNE LR9 CR1 channel ;;
    SET LR13 LR11 ; DEC LR12 1 ; BNE LR12 CR1 batch ;;
    HALT ;;
