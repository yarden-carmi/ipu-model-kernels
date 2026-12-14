{# Generalize the narrow AGG path: the destination lane now indexes the
   packed feature-major stream, and a dot consumes any number of K rows. #}
{% set chunks = (k + 127) // 128 %}
{% set full = cr.full ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1
{%- endmacro %}
{% macro product(more) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR1 {{ full }}{% if more %} ; LD.MULT.CYCLIC LR10 {{ cr.w }} LR0 ; INC LR10 1{% endif %}
{%- endmacro %}
{% macro planes(more) %}
{% for p in range(2) %}
    {{ product(more or not loop.last) }}{% if not loop.last %} ;;{% endif %}
{% endfor %}
{%- endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR12 CR0 ;;
    SET LR4 {{ cr.batches }} ; DEC LR12 1 ; DEC LR2 1 ;;
batch:
    SET LR8 CR0 ; SET LR5 {{ cr.features }} ; SET LR3 CR0 ;;
    SET LR1 CR0 ; DEC LR3 1 ;;
{% if bias %}
    SET LR13 {{ cr.width }} ;;
{% endif %}
feature:
    SET LR7 LR12 ; SET LR6 {{ cr.rows }} ;;
dot:
    BNE LR1 CR0 compute ;;
{% if bias %}
{% for p in range(2) %}
    LD.MULT R1 LR3 {{ cr.b }} ; INC LR3 1 ;;
    MULT.VE LR13 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
{% endfor %}
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ;;
{% endif %}
compute:
    LD.MULT.CYCLIC LR10 {{ cr.w }} LR0 ; SET LR9 LR7 ; SET LR10 LR8{% if chunks > 32 %} ; SET LR11 {{ cr.groups }}{% endif %} ;;
{% if chunks <= 32 %}
{% for j in range(chunks) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; INC LR9 1 ;;
    {{ planes(not loop.last) }} ;;
{% endfor %}
{% else %}
chunk:
{# Each K row needs three loads (input, high weight, residual weight)
   and two MULTs. The separate input load uses the only load slot. #}
{% for j in range(32) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; INC LR9 1 ;;
    {{ planes(true) }}{% if loop.last %} ; DEC LR11 1 ; BNE LR11 CR1 chunk{% endif %} ;;
{% endfor %}
{% for j in range((chunks - 1) % 32 + 1) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; INC LR9 1 ;;
    {{ planes(not loop.last) }} ;;
{% endfor %}
{% endif %}
    INC LR1 1 ; SET LR7 LR9 ;;
    BLT.S LR1 {{ cr.width }} advance ;;
    {{ store(cr.full) }} ; SET LR1 CR0 ;;
advance:
    DEC LR6 1 ; BNE LR6 CR1 dot ;;
    ADD LR8 LR10 CR1 ; DEC LR5 1 ; BNE LR5 CR1 feature ;;
    BEQ LR1 CR0 next_batch ;;
    {{ store(cr.tail) }} ;;
next_batch:
    SET LR12 LR7 ; DEC LR4 1 ; BNE LR4 CR1 batch ;;
    HALT ;;
