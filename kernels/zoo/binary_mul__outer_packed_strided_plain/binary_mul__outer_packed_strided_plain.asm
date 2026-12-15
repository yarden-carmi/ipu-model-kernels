{# Process one output row: alternate the two batches in the output lanes. #}
{% macro element(src, update) %}
    MULT.RC.VE LR1 {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ;;
    MULT.RC.VE LR2 {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.one }}.L ;;
    MULT.RC.VE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_c1 }}.L ; AGG.SUM LR4 {{ cr.one }}.L ; {{ update }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR3 CR0 ;;
    ADD LR3 LR2 LR2 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR9 CR0 ;;
    SET LR12 CR0 ; DEC LR9 1 ;;
channel:
    LD.MULT.CYCLIC LR12 {{ cr.c0 }} LR1 ; SET LR8 CR0 ;;
    LD.MULT.CYCLIC LR12 {{ cr.c2 }} LR2 ;;
    LD.MULT.CYCLIC LR12 {{ cr.c1 }} LR3 ;;
block:
    LD.MULT R0 LR6 {{ cr.in0 }} ; ADD LR10 LR6 {{ cr.batch_rows }} ;;
    LD.MULT R1 LR10 {{ cr.in0 }} ; SET LR5 CR0 ;;
{% for half in range(2) %}
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
pair_{{ half }}:
    {{ element('LR5', 'ADD LR11 LR5 LR2') }}
    {{ element('LR11', 'INC LR5 1 ; BLT.S LR4 ' ~ cr.last_pair ~ ' pair_' ~ half) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ;;
{% endfor %}
    INC LR6 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.block_count }} block ;;
    INC LR12 1 ; INC LR7 1 ; BLT.S LR7 {{ cr.channel_count }} channel ;;
    HALT ;;
