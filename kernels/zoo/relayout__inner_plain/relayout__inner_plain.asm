{# Eight items always end on a row boundary for widths divisible by 16.
   Walk source rows once, splitting their valid lanes at packed row boundaries. #}
{% macro segment(src, dst, n, end_tile) %}
{% set store = dst + n == 128 %}
{% if n == 128 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2{% if end_tile %} ; BLT.S LR1 {{ cr.rows }} tile{% endif %} ;;
{% else %}
    SET LR4 {{ cr.idxlo }} ; SET LR5 {{ cr.idxhi }} ; SET LR6 {{ cr.idxlo }} ;;
    SET LR7 {{ cr.idxhi }} ;;
{% for off in range(0, n, 8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0{% if off or src %} ; ADDBI LRD4 {{ 8 if off else src }}{% endif %}{% if off or dst %} ; ADDBI LRD6 {{ 8 if off else dst }}{% endif %}{% if loop.last and store %} ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2{% if end_tile %} ; BLT.S LR1 {{ cr.rows }} tile{% endif %}{% endif %} ;;
{% endfor %}
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; DEC LR2 1 ;;
tile:
{% for i in range(8) %}
{% for start in range(0, in0_d2, 128) %}
{% set valid = [128, in0_d2 - start] | min %}
{% set dst = (i * in0_d2 + start) % 128 %}
{% set first = [valid, 128 - dst] | min %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    INC LR1 1 ;;
    {{ segment(0, dst, first, i == 7 and start + first == in0_d2) }}
{% if first < valid %}
    {{ segment(first, 0, valid - first, false) }}
{% endif %}
{% endfor %}
{% endfor %}
    HALT ;;
