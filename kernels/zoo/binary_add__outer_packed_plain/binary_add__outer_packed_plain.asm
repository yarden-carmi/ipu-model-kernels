{# Load the other operand over R0 after MULT has sampled it. Keep the
   store pointer separate so the prefetch can address the following row. #}
{% macro row(mask, next=true, control='') %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ; {{ control }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if next %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ; {{ caller() if caller is defined else '' }} ;;
{% endmacro %}
{% macro group(width, full, tail, last) %}
{% for i in range(width - 1) %}
    {{ row(full) }}
{% endfor %}
    {% call row(tail, not last) %}{% if last %}HALT{% else %}BLT.S LR5 {{ cr.group_limit }} packed_groups{% endif %}{% endcall %}
{% endmacro %}

{% set pack = 128 // out0_d1 %}
{% set width = (out0_d3 + pack - 1) // pack %}
{% set groups = out0_d0 * out0_d2 %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.tail ~ '.L' %}
    SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if out0_d3 % pack == 0 or width == 1 %}
{% set mask = tail if width == 1 else full %}
{% if width * groups > 1 %}
rows:
    {% call row(mask) %}BLT.S LR5 {{ cr.fast_limit }} rows{% endcall %}
{% endif %}
    {% call row(mask, false) %}HALT{% endcall %}
{% elif width <= 32 %}
{% if groups > 1 %}
packed_groups:
    {{ group(width, full, tail, false) }}
{% endif %}
    {{ group(width, full, tail, true) }}
{% else %}
{% if groups > 1 %}
groups:
    SET LR7 {{ cr.width }} ;;
full_rows:
    {% call row(full, true, 'DEC LR7 1') %}BLT.S CR0 LR7 full_rows{% endcall %}
    {% call row(tail) %}BLT.S LR5 {{ cr.group_limit }} groups{% endcall %}
{% endif %}
    SET LR7 {{ cr.width }} ;;
final_full_rows:
    {% call row(full, true, 'DEC LR7 1') %}BLT.S CR0 LR7 final_full_rows{% endcall %}
    {% call row(tail, false) %}HALT{% endcall %}
{% endif %}
