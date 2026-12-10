{% set act = act_out0 | default('identity') %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.ds_store ~ '.L' %}
{% set body_segments = (k - 1) // 128 %}
{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for bit in range(value.bit_length()-1, -1, -1) %}
{% if not loop.first %}    ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endif %}
{% if (value // 2**bit) % 2 %}    INC {{ reg }} 1 ;;{% endif %}
{% endfor %}
{% endmacro %}
{% macro next_segment(mode='', count=false) %}
    {{ dot(full, mode) }}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR9 {{ full }} ; INC LR12 1 ; INC LR11 1{% if count %} ; INC LR13 1{% endif %} ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.w }} LR0 ;;
{% endmacro %}
{% macro dot(ds, mode='') %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ qi }} ; AGG.SUM{{ mode }} LR9 {{ ds }} ; INC LR11 1 ; LD.MULT.CYCLIC LR11 {{ cr.w }} LR0 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
{% if body_segments > 32 %}
    {{ number('LR15', body_segments) }}
{% endif %}
    SET LR2 {{ cr.out0_d0 }} ;;
batch:
    SET LR5 CR0 ;;
    {{ number('LR3', out0_d1) }}
head:
    {# The output view reinterprets contiguous linear output, rather than
       transposing it. LR5/LR6 carry the channel phase and input row at
       the head boundary; each feature starts from that same boundary. #}
    SET LR4 CR0 ;;
    {{ number('LR14', out0_d3) }}
feature:
    SET LR7 LR6 ; SET LR8 LR5 ; SET LR10 {{ cr.out0_d2 }} ;;
tile:
    SET LR9 CR0 ;;
slot:
    ADD LR11 LR8 LR4 ; SET LR12 LR7 ; SET LR13 CR0 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    INC LR11 2 ; LD.MULT.CYCLIC LR11 {{ cr.w }} LR0 ;;
{% if body_segments <= 32 %}
{% for seg in range(body_segments) %}
    {{ next_segment('.FIRST' if loop.first else '') }}
{% endfor %}
{% else %}
    {{ next_segment('.FIRST', true) }}
    BEQ LR13 LR15 final_segment ;;
segment:
    {{ next_segment('', true) }}
    BNE LR13 LR15 segment ;;
{% endif %}
final_segment:
    {{ dot(cr.ds_store ~ '.H', '.FIRST' if k <= 128 else '') }}
{% if bias %}
    ADD LR11 LR8 LR4 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_store }}.H {{ qi }} ; AGG.SUM LR9 {{ cr.ds_store }}.H ; LD.MULT.CYCLIC LR11 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_tail }}.H {{ qi }} ; AGG.SUM LR9 {{ cr.ds_tail }}.H ; INC LR11 1 ; LD.MULT.CYCLIC LR11 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_tail }}.H {{ qi }} ; AGG.SUM LR9 {{ cr.ds_tail }}.H ; ADD LR8 LR8 {{ cr.phase_stride }}{% if body_segments <= 32 %} ; BNE LR8 {{ cr.phase_last }} phase_ready{% endif %} ;;
{% else %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_store }}.H {{ qi }} ; AGG.SUM LR9 {{ cr.ds_store }}.H ; ADD LR8 LR8 {{ cr.phase_stride }}{% if body_segments <= 32 %} ; BNE LR8 {{ cr.phase_last }} phase_ready{% endif %} ;;
{% endif %}
{% if body_segments > 32 %}
    BNE LR8 {{ cr.phase_span }} phase_ready ;;
{% endif %}
    SET LR8 CR0 ; ADD LR7 LR7 {{ cr.pitch }} ;;
phase_ready:
    INC.MODP2 LR9 CR1 7 ; DEC LR10 1 ; BEQ LR10 CR1 last_tile ;;
    BNE LR9 CR0 slot ;;
    ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ qo }} {{ cr.out0 }} LR1 ; B tile_next ;;
tile_next:
    INC LR1 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act }} {{ cr.ds_tail }}.L {{ qo }} {{ cr.out0 }} LR1 ; DEC LR14 1 ; ADD LR4 LR4 {{ cr.channel_stride }} ;;
    INC LR1 1 ; BNE LR14 CR0 feature ;;
    SET LR5 LR8 ; SET LR6 LR7 ; DEC LR3 1 ; BNE LR3 CR1 head ;;
    DEC LR2 1 ; BNE LR2 CR1 batch ;;
    HALT ;;
