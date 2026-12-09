{# Unpack the two adjacent spatial positions in each input group. #}
{% if in0_d1 == 64 and in0_d3 % 2 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR3 CR0 ; SET LR4 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    INC LR4 64 ;;
fast_pair:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.tail_channels }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    MULT.RC.VE LR4 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.tail_channels }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR3 1 ; BLT.S LR3 {{ cr.fast_last }} fast_pair ;;
    HALT ;;
{% else %}
{% macro item(slot) %}
{% for chunk in range((in0_d1 + 127) // 128) %}
{% set start = slot * in0_d1 + chunk * 128 %}
{% set count = [128, in0_d1 - chunk * 128]|min %}
{% for sr in range(start // 128, (start + count + 127) // 128) %}
{% set lo = [start, sr * 128]|max %}
{% set hi = [start + count, (sr + 1) * 128]|min %}
    SET LR2 LR10 ; SET LR4 {{ cr.idxlo }} ; SET LR5 {{ cr.idxhi }} ;;
    SET LR6 {{ cr.idxlo }} ; SET LR7 {{ cr.idxhi }} ;;
    {% if sr %}INC LR2 {{ sr }} ;;{% endif %}
    {% if lo % 128 %}ADDBI LRD4 {{ lo % 128 }} ;;{% endif %}
    {% if lo - start %}ADDBI LRD6 {{ lo - start }} ;;{% endif %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% for k in range((hi - lo + 7) // 8) %}
{% set n = [8, hi - lo - 8*k]|min %}
    {% if n < 8 %}ADDBI LRD4 {{ n - 8 }} ; ADDBI LRD6 {{ n - 8 }} ;;{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 {{ 8 - n }} {% if k %}; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %} ;;
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.tail_channels if chunk == (in0_d1 - 1) // 128 else cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR10 CR0 ;;
    DEC LR1 1 ; SET LR11 CR0 ;;
outer:
    SET LR12 CR0 ;;
pair:
    {{ item(0) }}
    {% if in0_d3 % 2 == 0 %}{{ item(1) }}{% else %}
    BLT.S LR12 {{ cr.pair_last }} second ;;
    B after_second ;;
second:
    {{ item(1) }}
after_second:
    {% endif %}
    ADD LR10 LR10 {{ cr.pair_rows }} ; INC LR12 1 ; BLT.S LR12 {{ cr.pair_last }} pair ;;
    INC LR11 1 ; BLT.S LR11 {{ cr.outer_last }} outer ;;
    HALT ;;
{% endif %}
