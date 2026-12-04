{% set chunks = (k + 127) // 128 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro load_weight(slot) %}LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
{% endmacro %}
{% macro dot(next) %}
{% for j in range(chunks) %}
    MULT.RC.VV LR{{ j }} R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR6 {{ full }}{% if j == 0 %} ; INC LR6 1{% endif %}{% if next or not loop.last %} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %}{% if next and loop.last %} ; BLT.S LR6 LR13 position{% endif %} ;;
{% endfor %}
{% endmacro %}
{% if in0_d0 == 1 and in0_d1 == 1 %}
    # Use the K axis for each dot, keeping every input chunk resident.
{% for j in range(chunks) %}
    SET LR{{ j }} {{ 'LR' ~ (j - 1) if j else 'CR0' }} ; SET LR5 CR0 ;;
    INC LR{{ j }} {{ 128 if j else 0 }} ; INC LR5 {{ j }} ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR{{ j }} ;;
{% endfor %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR4 CR0 ;;
    DEC LR7 1 ; DEC LR4 1 ; SET LR9 {{ cr.n }} ;;
single_feature:
    INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT R1 LR4 {{ cr.w }} ;;
{% for j in range(chunks) %}
    MULT.RC.VV LR{{ j }} R{{ (j + 1) % 2 }} 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR6 {{ full }}{% if not loop.last %} ; INC LR4 1 ; LD.MULT R{{ j % 2 }} LR4 {{ cr.w }}{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; DEC LR9 1 ; BNE LR9 CR1 single_feature ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 {{ cr.in0_d0 }} ;;
    INC LR1 128 ; SET LR7 CR0 ; SET LR10 CR0 ;;
    ADD LR2 LR1 LR1 ; SET LR11 CR0 ;;
    ADD LR3 LR2 LR1 ; DEC LR7 1 ; DEC LR10 1 ;;
batch:
    SET LR9 {{ cr.n }} ; SET LR4 CR0 ;;
feature:
    SET LR5 LR10 ; SET LR12 {{ cr.in0_d1 }} ; SET LR11 LR4 ;;
{% for j in range(chunks) %}
    {{ load_weight('LR' ~ j) }} ;;
{% endfor %}
    INC LR4 1 ;;
tile:
    SET LR13 LR1 ; SET LR6 CR0 ; BGE.S LR12 LR1 init ;;
    SET LR13 LR12 ;;
init:
    LD.MULT R1 LR11 {{ cr.w }} ; SUB LR12 LR12 LR13 ; DEC LR13 1 ; DEC LR6 1 ;;
    MULT.VE LR1 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; DEC LR13 {{ 2 if chunks == 1 else 1 }} ; BEQ LR13 CR0 drain ;;
position:
    {{ dot(true) }}
drain:
    {{ dot(false) }}
    BEQ LR12 CR0 last_tile ;;
    {{ store(cr.full) }}
    B tile ;;
last_tile:
    {{ store(cr.tail) }}
    DEC LR9 1 ; BNE LR9 CR1 feature ;;
    SET LR10 LR5 ; DEC LR8 1 ; BNE LR8 CR1 batch ;;
    HALT ;;
{% endif %}
