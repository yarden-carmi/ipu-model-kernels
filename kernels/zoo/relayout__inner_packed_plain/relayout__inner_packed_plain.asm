{# Walk output channels in blocks, gathering each channel's spatial rows. #}
{% macro channel(c, label) %}
    SET LR1 LR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
    INC LR1 {{ (c // 4) * ((4 * in0_d3 + 127) // 128) + (c % 4) * in0_d3 // 128 }} ; INC LR2 {{ ((c % 4) * in0_d3) % 128 // 16 * 16 }} ;;
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR4 ;;
{% if in0_d2 > 1 %}
{{label}}_{{c}}:
{% if in0_d3 == 8 and c % 2 == 1 %}
    MULT.RC.VE LR2 CR1 0 LR4 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD8 LRD10 0 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR4 ;
{% else %}
    MULT.RC.VE LR2 CR1 0 LR4 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR4 ;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;
    ADD LR1 LR1 {{cr.heightstride}} ; INC LR3 1 ; INC LR6 1 ; BLT.S LR6 {{cr.height}} {{label}}_{{c}} ;;
{% endif %}
{% if in0_d3 == 8 and c % 2 == 1 %}
    MULT.RC.VE LR2 CR1 0 LR4 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD8 LRD10 0 ;;
{% else %}
    MULT.RC.VE LR2 CR1 0 LR4 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ; INC LR3 1 ;;
{% endmacro %}
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR7 CR0 ; DEC LR3 1 ;;
{% if in0_d3 == 8 %}
    SET LR8 {{cr.bytes_lo}} ; SET LR9 {{cr.bytes_hi}} ; SET LR10 {{cr.bytes_lo}} ;;
    SET LR11 {{cr.bytes_hi}} ; ADDBI LRD8 8 ;;
{% endif %}
batch:
    SET LR0 LR7 ; SET LR12 CR0 ;;
{% if in0_d1 // 32 %}
block:
{% for c in range(32) %}
    {{channel(c, 'full')}}
{% endfor %}
    ADD LR0 LR0 {{cr.blockstride}} ; INC LR12 1 ; BLT.S LR12 {{cr.blocks}} block ;;
{% endif %}
{% for c in range(in0_d1 % 32) %}
    {{channel(c, 'tail')}}
{% endfor %}
    ADD LR7 LR7 {{cr.batchstride}} ; INC LR5 1 ; BLT.S LR5 {{cr.batches}} batch ;;
    HALT ;;
