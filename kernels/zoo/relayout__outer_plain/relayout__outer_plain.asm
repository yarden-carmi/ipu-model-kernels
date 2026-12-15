{# Gather width positions from the fixed channel-lane input, one output row at a time; unroll seven-wide rows. #}
{% macro gather(label, count, ds) %}
    SUB LR6 LR5 {{cr.step}} ; SET LR7 CR0 ;;
    LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.step}} ; DEC LR7 1 ;;
{% if count == 7 %}
{% for i in range(count - 1) %}
    MULT.EE LR11 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.step}} ; INC LR7 1 ;;
{% endfor %}
{% elif count > 1 %}
    SET LR15 CR0 ;;
{% if count >= 3 %} INC LR15 {{count - 3}} {% else %} DEC LR15 1 {% endif %} ;;
{{label}}:
    MULT.EE LR11 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.step}} ; INC LR7 1 ; BLT.S LR7 LR15 {{label}} ;;
{% endif %}
    MULT.EE LR11 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE identity {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR10 CR0 ;;
batch:
    SET LR3 LR2 ; SET LR11 CR0 ; SET LR9 CR0 ;;
channel:
    SET LR4 LR3 ; SET LR8 CR0 ;;
height:
    SET LR5 LR4 ;;
{% if in0_d3 // 128 %}
    SET LR14 CR0 ;;
full_chunk:
    {{gather('full_pixel', 128, cr.full)}}
    ADD LR5 LR6 {{cr.step}} ; INC LR14 1 ; BLT.S LR14 {{cr.fullchunks}} full_chunk ;;
{% endif %}
{% if in0_d3 % 128 %}
    {{gather('tail_pixel', in0_d3 % 128, cr.tail)}}
{% endif %}
    ADD LR4 LR4 {{cr.heightstep}} ; INC LR8 1 ; BLT.S LR8 {{cr.height}} height ;;
    INC.MODP2 LR11 CR1 7 ; INC LR9 1 ;;
    BNE LR11 CR0 no_carry ;;
    INC LR3 1 ;;
no_carry:
    BLT.S LR9 {{cr.channel}} channel ;;
    ADD LR2 LR2 {{cr.batchstep}} ; INC LR10 1 ; BLT.S LR10 {{cr.batchlimit}} batch ;;
    HALT ;;
