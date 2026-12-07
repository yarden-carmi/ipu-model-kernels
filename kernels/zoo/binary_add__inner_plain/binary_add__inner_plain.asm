# LR7: base of the current 128-lane in1 block; LR1: lane within it.
# LR2: chunk base, LR3: current gather row, LR4: gather destination - 1.
# LR5: last output row, LR9: block within batch.
{% macro seed() %}
    LD.MULT R0 LR2 {{ cr.in1 }} ; SET LR3 LR2 ; SET LR4 LR11 ;;
{% endmacro %}
{% macro gather_add(id, advance, prefetch, control='') %}
gather_{{ id }}:
    MULT.EE LR1 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ; ADD LR3 LR3 {{ cr.blocks }} ; LD.MULT R0 LR3 {{ cr.in1 }} ; BLT.S LR4 LR10 gather_{{ id }} ;;
    MULT.EE LR1 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} {% if advance %}; {{ advance }}{% endif %} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 {% if prefetch %}; LD.MULT R0 LR2 {{ cr.in1 }} ; SET LR3 LR2 ; SET LR4 LR11{% endif %} {% if control %}; {{ control }}{% endif %} ;;
{% endmacro %}

    DEC LR11 1 ; SET LR10 {{ cr.lane_limit }} ;;
    SET LR5 LR11 ; DEC LR10 2 ;;
block:
    SET LR2 LR7 ; SET LR1 CR0 ;;
{% set chunks = out0_d2 // 128 %}
{% set next_chunk = 'ADD LR2 LR2 ' ~ cr.chunkstep %}
{% if chunks <= 32 %}
    {{ seed() }}
{% for i in range(chunks) %}
    {% if i == chunks - 1 %}
{{ gather_add(i, 'SET LR2 LR7', true, 'INC LR1 1 ; BLT.S LR1 ' ~ cr.lane_limit ~ ' gather_0') }}
    {% else %}
{{ gather_add(i, next_chunk, true) }}
    {% endif %}
{% endfor %}
{% else %}
lane:
    SET LR2 LR7 ; SET LR6 CR0 ;;
chunk:
    {{ seed() }}
{{ gather_add('runtime', next_chunk, false, 'INC LR6 1') }}
    BLT.S LR6 {{ cr.chunks }} chunk ;;
    INC LR1 1 ; BLT.S LR1 {{ cr.lane_limit }} lane ;;
{% endif %}
    SET LR8 LR5 ; INC LR7 1 ; INC LR9 1 ;;
    INC LR8 1 ;;
    BEQ LR8 {{ cr.rows }} finished ;;
    BLT.S LR9 {{ cr.blocks }} block ;;
    SET LR9 CR0 ; ADD LR7 LR7 {{ cr.batchjump }} ; B block ;;
finished:
    HALT ;;
