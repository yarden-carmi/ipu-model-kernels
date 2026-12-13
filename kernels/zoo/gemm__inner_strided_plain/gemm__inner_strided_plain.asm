{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro mac(extra='') %}
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR7 {{ f }} {{ extra }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR8 {{ cr.minusone }} ;;
    SET LR10 LR11 ;;
batch:
    SET LR9 {{ cr.in0_d2 }} ;;
row:
    SET LR6 LR15 ; SET LR4 {{ cr.minusone }} ; SET LR7 CR0 ;;
channel:
    SET LR2 LR8 ; LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
    MULT.EE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ; SET LR12 {{ cr.chunks }} ;;
{% if chunks <= 32 %}
{% for step in range(chunks - 1) %}
    {{ mac('; LD.MULT R0 LR4 ' ~ cr.w ~ ' ; INC LR4 1') }}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
{% endfor %}
{% else %}
    SET LR12 {{ cr.groups }} ;;
chunk:
{% for step in range(16) %}
    {{ mac('; LD.MULT R0 LR4 ' ~ cr.w ~ ' ; INC LR4 1') }}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 {% if loop.last %}; DEC LR12 1 ; BNE LR12 CR1 chunk{% endif %} ;;
{% endfor %}
{% for step in range((chunks - 1) % 16) %}
    {{ mac('; LD.MULT R0 LR4 ' ~ cr.w ~ ' ; INC LR4 1') }}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
{% endfor %}
{% endif %}
    {{ mac('; DEC LR6 1 ; BEQ LR7 ' ~ cr.last ~ ' store_full') }}
    INC LR7 1 ; BNE LR6 CR0 channel ;;
{% if n % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endif %}
    B row_done ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR7 CR0 ; BNE LR6 CR0 channel ;;
row_done:
    ADD LR8 LR8 {{ cr.chunks }} ; DEC LR9 1 ; BNE LR9 CR1 row ;;
    DEC LR10 1 ; BNE LR10 CR1 batch ;;
    HALT ;;
