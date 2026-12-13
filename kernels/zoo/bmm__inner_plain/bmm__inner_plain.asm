{# One query per batch. R0 supplies a chunk of 128 query scalars;
   each MAC consumes the current RHS row and prefetches its successor. #}
{% macro mac(first) -%}
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro step(first, branch='') %}
    {{ mac(first) }} INC LR2 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 {{ branch }} ;;
{% endmacro %}

{% macro chunk(tag, first) %}
{{ tag }}:
    SET LR2 CR0 ; SET LR6 LR5 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    BLE.S LR6 {{ cr.chunk_size }} {{ tag }}_width ;;
    SET LR6 {{ cr.chunk_size }} ;;
{{ tag }}_width:
    SUB LR5 LR5 LR6 ; DEC LR2 1 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;
    {% if first %}BEQ LR6 CR1 first_single{% else %}BEQ LR6 CR1 last{% endif %} ;;
    DEC LR6 3 ;;
{% if first %}
    {{ step(true, '; BEQ LR6 LR2 last') }}
{% endif %}
{{ tag }}_loop:
    {{ step(false, '; BLT.S LR2 LR6 ' ~ tag ~ '_loop') }}
    B last ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR7 CR0 ; SET LR8 {{ cr.groups }} ;;
batch:
    SET LR5 {{ cr.k }} ;;
    {{ chunk('first_chunk', true) }}
    {{ chunk('next_chunk', false) }}
first_single:
    {{ mac(true) }} INC LR2 1 ; INC LR3 1 ; INC LR4 1 ; B store ;;
last:
    {{ mac(false) }} INC LR2 1 ; INC LR3 1 ; INC LR4 1 ; BNE LR5 CR0 next_chunk ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ; DEC LR8 1 ; BNE LR8 CR1 batch ;;
    HALT ;;
