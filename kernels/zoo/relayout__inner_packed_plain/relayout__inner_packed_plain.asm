{% macro copy(ds, branch='') %}
    LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 {% if branch %}; INC LR5 1 ; BLT.S LR5 {{ branch }}{% endif %} ;;
{% endmacro %}
{% if in0_d2 % 2 == 0 and in0_d3 * 2 <= 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; DEC LR2 1 ; SET LR3 CR0 ;;
    LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ;;
fast_row:
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{cr.in0}} ; ACTIVATE.QUANTIZE identity {% if in0_d3 * 2 == 128 %}{{cr.full}}{% else %}{{cr.packed_tail}}{% endif %}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{cr.rows}} fast_row ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; DEC LR2 1 ; SET LR3 CR0 ;;
plane:
{% if in0_d2 // 2 %}
    SET LR4 CR0 ;;
group:
{% if (in0_d3 * 2) // 128 %}
    SET LR5 CR0 ;;
packed_chunk:
    {{ copy(cr.full, cr.packed_chunks ~ ' packed_chunk') }}
{% endif %}
{% if (in0_d3 * 2) % 128 %}
    {{ copy(cr.packed_tail) }}
{% endif %}
    INC LR4 1 ; BLT.S LR4 {{cr.groups}} group ;;
{% endif %}
{% if in0_d2 % 2 %}
{% if in0_d3 // 128 %}
    SET LR5 CR0 ;;
single_chunk:
    {{ copy(cr.full, cr.single_chunks ~ ' single_chunk') }}
{% endif %}
{% if in0_d3 % 128 %}
    {{ copy(cr.single_tail) }}
{% endif %}
{% if ((in0_d3 * 2 + 127) // 128) > ((in0_d3 + 127) // 128) %}
    ADD LR1 LR1 {{cr.padding_rows}} ; ADD LR2 LR2 {{cr.padding_rows}} ;;
{% endif %}
{% endif %}
    INC LR3 1 ; BLT.S LR3 {{cr.planes}} plane ;;
    HALT ;;
{% endif %}
