{# Join consecutive 64-element packed rows using eight-lane reshapes. #}
{% macro half(second, last, ds) %}
    LD.MULT R0 LR8 {{cr.in0}} ; INC LR8 1 ; SET LR2 {{cr.indices0}} ; SET LR3 {{cr.indices1}} ;;
    SET LR4 {{cr.indices64 if second else cr.indices0}} ; SET LR5 {{cr.indices68 if second else cr.indices1}} ;;
{% for j in range(8) %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD2 LRD4 0 {% if j %}; ADDBI LRD2 8 ; ADDBI LRD4 8{% endif %} {% if loop.last and last %}; ACTIVATE.QUANTIZE identity {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    DEC LR1 1 ; DEC LR8 1 ; SET LR10 CR0 ;;
row:
{% if in0_d1 // 128 %}
    SET LR9 CR0 ;;
chunk:
    {{ half(false, false, cr.full) }}
    {{ half(true, true, cr.full) }}
    INC LR9 1 ; BLT.S LR9 {{cr.chunks}} chunk ;;
{% endif %}
{% if in0_d1 % 128 %}
    {{ half(false, true, cr.tail) }}
{% endif %}
    INC LR10 1 ; BLT.S LR10 {{cr.rows}} row ;;
    HALT ;;
