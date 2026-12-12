{# Pack nine successive input rows into the output row group. #}
{% set w = in0_d3 %}
{% set group_rows = (9 * w + 127) // 128 %}
{% macro group(n) %}
{% for r in range(group_rows) %}
{% set start = r * 128 %}
{% set end = [start + 128, n * w] | min %}
    MULT.RC.VE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
{% if end > start %}
{% for i in range(9) %}
{% set a = [start, i * w] | max %}
{% set b = [end, (i + 1) * w] | min %}
{% if b > a %}
    SET LR4 LR1 ;;
    INC LR4 {{i}} ; LD.MULT.CYCLIC LR4 {{cr.in0}} LR0 ;;
{% if b - a >= 8 %}
    SET LR10 {{cr.src_lo}} ; SET LR11 {{cr.src_hi}} ; SET LR12 {{cr.src_lo}} ;;
    SET LR13 {{cr.src_hi}} ;;
{% endif %}
{% for j in range((b - a + 7) // 8) %}
{% set count = [8, b - a - j * 8] | min %}
{% if count < 8 %}
    SET LR10 {{cr.src_lo}} ; SET LR11 {{cr.src_hi}} ; SET LR12 {{cr.src_lo}} ;;
    SET LR13 {{cr.src_hi}} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD10 LRD12 {{8 - count}} ; ADDBI LRD10 {{(a - i * w + j * 8 - (8 - count)) % 256}} ; ADDBI LRD12 {{(a - start + j * 8 - (8 - count)) % 256}} ;;
{% elif j == 0 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD10 LRD12 0 ; ADDBI LRD10 {{a - i * w}} ; ADDBI LRD12 {{a - start}} ;;
{% else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD10 LRD12 0 ; ADDBI LRD10 8 ; ADDBI LRD12 8 ;;
{% endif %}
{% endfor %}
{% endif %}
{% endfor %}
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.empty if end <= start else (cr.full if end - start == 128 else (cr.full_tail if n == 9 else cr.last_tail))}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    INC LR2 1 ;;
{% endfor %}
    INC LR1 {{n}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR9 CR0 ;;
plane:
{% if in0_d2 // 9 > 0 %}
    SET LR3 CR0 ;;
groups:
    {{group(9)}}
    INC LR3 1 ; BLT.S LR3 {{cr.group_bound}} groups ;;
{% endif %}
{% if in0_d2 % 9 %}
    {{group(in0_d2 % 9)}}
{% endif %}
    INC LR9 1 ; BLT.S LR9 {{cr.planes}} plane ;;
    HALT ;;
