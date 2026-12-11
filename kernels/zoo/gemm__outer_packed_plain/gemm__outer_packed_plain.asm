{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qr = cr.qf_in1 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ qo }} {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR7 1 ; DEC LR4 1 ; BNE LR4 CR1 tile ;;
{% endmacro %}
{% macro chunk(tag, count, repeat=false) %}
    LD.MULT R0 LR11 {{ cr.w }} ; INC LR11 1 ; SET LR9 {{ cr.minusone }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; ADD LR8 LR8 {{ cr.blocks }} ; SET LR14 CR0 ;;
{% if count > 1 %}
    INC LR14 {{ count - 1 }} ;;
    DEC LR14 2 ;;
{{ tag }}_mac:
    MULT.RC.VE LR0 LR9 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR9 1 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; ADD LR8 LR8 {{ cr.blocks }} ; BLT.S LR9 LR14 {{ tag }}_mac ;;
{% endif %}
    MULT.RC.VE LR0 LR9 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR9 1 {% if repeat %}; DEC LR10 1 ; BNE LR10 CR1 {{ tag }}_chunk{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 {{ cr.minusone }} ; SET LR3 CR0 ;;
    SET LR5 {{ cr.minusone }} ; SET LR6 {{ cr.minusone }} ; SET LR12 {{ cr.s0_n }} ;;
    SET LR15 CR0 ;;
    INC LR15 127 ;;
channel:
    SET LR4 {{ cr.blocks }} ; SET LR7 CR0 ;;
tile:
    SET LR13 {{ cr.minusone }} ; SET LR14 LR15 ; BNE LR4 CR1 residual_load ;;
    SET LR14 {{ cr.tile_tail }} ;;
residual_load:
    # A segment ends at the output tail or the next physical residual row.
    SUB LR1 LR15 LR2 ; LD.MULT R0 LR3 {{ cr.in1 }} ;;
    ADD LR1 LR1 LR13 ;;
    BLT.S LR1 LR14 segment_limit ;;
    SET LR1 LR14 ;;
segment_limit:
    DEC LR1 1 ;;
residual_lane:
    MULT.EE LR2 CR1 0 LR0 {{ full }} {{ qr }} ; AGG.SUM.FIRST LR13 {{ cr.full }}.H ; INC LR2 1 ; INC LR13 1 ; BLT.S LR13 LR1 residual_lane ;;
    BEQ LR2 LR15 residual_row_end ;;
    B dot ;;
residual_row_end:
    SET LR2 {{ cr.minusone }} ; INC LR3 1 ; BLT.S LR13 LR14 residual_load ;;
dot:
    SET LR11 LR6 ; SUB LR8 LR7 {{ cr.blocks }} ; SET LR10 {{ cr.full_chunks }} ;;
    LD.MULT R0 LR11 {{ cr.w }} ; INC LR11 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
{% if s0_k >= 128 %}
full_chunk:
    {{ chunk('full', 128, true) }}
{% endif %}
{% if s0_k % 128 %}
    {{ chunk('tail', s0_k % 128) }}
{% endif %}
    BEQ LR4 CR1 last_tile ;;
    {{ store(cr.full) }}
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR6 LR11 ; DEC LR12 1 ; BNE LR12 CR1 channel ;;
    HALT ;;
