{% set c = in0_d1 %}
{% set chunks = (c + 127) // 128 %}
{% set outrows = ((2 * c + 255) // 256) * 2 %}
{% macro pack_group(odd=false) %}
{% for r in range(outrows) %}
    {% for p in range(2) %}
    {% if not odd or p == 0 %}
    {% for k in range(chunks) %}
    {% set start = [r * 128, p * c + k * 128] | max %}
    {% set end = [(r + 1) * 128, p * c + [c, (k + 1) * 128] | min] | min %}
    {% if end > start %}
    SET LR10 LR1 ; SET LR11 CR0 ;;
    INC LR10 {{ p * chunks + k }} ; INC LR11 {{ k }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR11 {{ cr.in1 }} ;;
    SET LR4 {{ cr.idxlo }} ; SET LR5 {{ cr.idxhi }} ; SET LR6 {{ cr.idxlo }} ;;
    SET LR7 {{ cr.idxhi }} ;;
    {% set src = start - p * c - k * 128 %}
    {% set dst = start - r * 128 %}
    {% if src or dst %}{% if src %}ADDBI LRD4 {{ src }}{% endif %}{% if src and dst %} ; {% endif %}{% if dst %}ADDBI LRD6 {{ dst }}{% endif %} ;;{% endif %}
    {% for i in range((end - start + 7) // 8) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 {{ 8 - [8, end - start - 8 * i] | min }} {% if not loop.first %}; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %} ;;
    {% endfor %}
    {% endif %}
    {% endfor %}
    {% endif %}
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if odd and r * 128 >= c %}{{ cr.zero }}{% elif odd and (r + 1) * 128 >= c %}{{ cr.odd_tail }}{% elif not odd and r * 128 >= 2 * c %}{{ cr.zero }}{% elif not odd and (r + 1) * 128 >= 2 * c %}{{ cr.tail }}{% else %}{{ cr.full }}{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% endfor %}
    INC LR1 {{ chunks if odd else 2 * chunks }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR8 CR0 ; DEC LR3 1 ;;
row_loop:
{% if in0_d3 // 2 %}
    SET LR9 CR0 ;;
pair_loop:
    {{ pack_group() }}
    INC LR9 1 ; BLT.S LR9 {{ cr.pairs }} pair_loop ;;
{% endif %}
{% if in0_d3 % 2 %}{{ pack_group(true) }}{% endif %}
    INC LR8 1 ; BLT.S LR8 {{ cr.rows }} row_loop ;;
    HALT ;;
