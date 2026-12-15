{% macro gather(label, count, ds) %}
    SET LR7 CR0 ; SUB LR5 LR5 {{cr.step}} ;;
    DEC LR7 1 ; LD.MULT R0 LR5 {{cr.in0}} ; ADD LR5 LR5 {{cr.step}} ;;
{% if count > 1 and count <= 32 %}
{% for i in range(count - 1) %}
    MULT.EE LR11 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; LD.MULT R0 LR5 {{cr.in0}} ; ADD LR5 LR5 {{cr.step}} ; INC LR7 1 ;;
{% endfor %}
{% elif count > 1 %}
    SET LR15 CR0 ;;
{% if count == 2 %}    DEC LR15 1 ;;{% else %}    INC LR15 {{count - 3}} ;;{% endif %}
{{label}}:
    MULT.EE LR11 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; LD.MULT R0 LR5 {{cr.in0}} ; ADD LR5 LR5 {{cr.step}} ; INC LR7 1 ; BLT.S LR7 LR15 {{label}} ;;
{% endif %}
    MULT.EE LR11 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ; ADD LR5 LR5 {{cr.step}} ;;
    ACTIVATE.QUANTIZE identity {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endmacro %}
{% macro group(label, count, ds) %}
{% for i in range((count + 127) // 128) %}
    {{gather(label ~ '_' ~ i, [128, count - i * 128] | min, cr.full if count - i * 128 >= 128 else ds)}}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR10 CR0 ;;
batch:
    SET LR3 LR2 ; SET LR11 CR0 ; SET LR9 CR0 ;;
channel:
    SET LR5 LR3 ; SET LR8 CR0 ;;
{% if in0_d2 // 9 %}
groups:
    {{group('full', 9 * in0_d3, cr.group_tail)}}
    INC LR8 1 ; BLT.S LR8 {{cr.groups}} groups ;;
{% endif %}
{% if in0_d2 % 9 %}
    {{group('last', (in0_d2 % 9) * in0_d3, cr.tail)}}
{% for i in range((9 * in0_d3 + 127) // 128 - ((in0_d2 % 9) * in0_d3 + 127) // 128) %}
    ACTIVATE.QUANTIZE identity {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endfor %}
{% endif %}
    INC.MODP2 LR11 CR1 7 ; INC LR9 1 ;;
    BNE LR11 CR0 no_carry ;;
    INC LR3 1 ;;
no_carry:
    BLT.S LR9 {{cr.channel}} channel ;;
    ADD LR2 LR2 {{cr.batchstep}} ; INC LR10 1 ; BLT.S LR10 {{cr.batchlimit}} batch ;;
    HALT ;;
