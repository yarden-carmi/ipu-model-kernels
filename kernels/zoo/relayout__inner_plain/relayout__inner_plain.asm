{# Split each 128-lane row into four packed output rows. #}
{% macro group(n, ds, advance) %}
    SET LR4 {{cr.indices0}} ; SET LR5 {{cr.indices1}} {% if advance %}; ADDBI LRD2 8{% endif %} ;;
{% for j in range((n + 7) // 8) %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD2 LRD4 0 {% if j %}; ADDBI LRD2 8 ; ADDBI LRD4 8{% endif %} {% if loop.last %}; ACTIVATE.QUANTIZE identity {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    DEC LR1 1 ; DEC LR8 1 ; SET LR10 CR0 ;;
row:
    SET LR9 CR0 ;;
{% if in0_d2 // 128 > 0 %}
chunk:
    LD.MULT R0 LR8 {{cr.in0}} ; INC LR8 1 ; SET LR2 {{cr.indices0}} ; SET LR3 {{cr.indices1}} ;;
{% for g in range(4) %}
    {{ group(32, cr.tail, g > 0) }}
{% endfor %}
    INC LR9 1 ; BLT.S LR9 {{cr.chunks}} chunk ;;
{% endif %}
{% if in0_d2 % 128 %}
    LD.MULT R0 LR8 {{cr.in0}} ; INC LR8 1 ; SET LR2 {{cr.indices0}} ; SET LR3 {{cr.indices1}} ;;
{% for g in range((in0_d2 % 128 + 31) // 32) %}
    {{ group([32, in0_d2 % 128 - 32*g] | min, cr.last if loop.last else cr.tail, g > 0) }}
{% endfor %}
{% endif %}
    INC LR10 1 ; BLT.S LR10 {{cr.rows}} row ;;
    HALT ;;
