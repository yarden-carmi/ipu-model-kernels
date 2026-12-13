{# Split each input feature row into 32-lane output rows. #}
{% macro group(mask, first) %}
{% for i in range(4) %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD2 LRD4 0 {% if not loop.first %}; ADDBI LRD2 8 ; ADDBI LRD4 8{% elif not first %}; ADDBI LRD2 8{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{mask}} {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; SET LR4 {{cr.idxlo}} ; SET LR5 {{cr.idxhi}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; DEC LR1 1 ;;
row:
{% if in0_d2 // 128 %}
    SET LR10 CR0 ;;
chunk:
    SET LR2 {{cr.idxlo}} ; SET LR3 {{cr.idxhi}} ; LD.MULT R0 LR8 {{cr.in0}} ;;
    SET LR4 {{cr.idxlo}} ; SET LR5 {{cr.idxhi}} ; INC LR8 1 ;;
{% for i in range(4) %}
    {{group(cr.full ~ '.H', loop.first)}}
{% endfor %}
    INC LR10 1 ; BLT.S LR10 {{cr.chunks}} chunk ;;
{% endif %}
{% if in0_d2 % 128 %}
    SET LR2 {{cr.idxlo}} ; SET LR3 {{cr.idxhi}} ; LD.MULT R0 LR8 {{cr.in0}} ;;
    SET LR4 {{cr.idxlo}} ; SET LR5 {{cr.idxhi}} ; INC LR8 1 ;;
{% for i in range((in0_d2 % 128 + 31) // 32) %}
    {{group(cr.tail ~ '.L' if loop.last else cr.full ~ '.H', loop.first)}}
{% endfor %}
{% endif %}
    INC LR9 1 ; BLT.S LR9 {{cr.rows}} row ;;
    HALT ;;
