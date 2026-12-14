{# One row feeds 32 consecutive one-lane output rows when both other axes are singleton. #}
{% if in0_d0 == 1 and in0_d1 == 1 %}
{% macro single(n) %}
    SET LR12 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    DEC LR12 1 ; INC LR1 1 ;;
{% for i in range(n) %}
    MULT.EE LR12 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR0 {{cr.one}}.L ; ACTIVATE.QUANTIZE identity {{cr.one}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR12 1 ; INC LR2 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR3 CR0 ;;
{% if in0_d2 // 32 %}
group:
    {{ single(32) }}
    INC LR3 1 ; BLT.S LR3 {{lr.groups}} group ;;
{% endif %}
{% if in0_d2 % 32 %}
    {{ single(in0_d2 % 32) }}
{% endif %}
    HALT ;;
{% else %}
{# Gather one scalar from each input row into an output row. #}
{% macro gather(n, label, ds) %}
    SET LR4 CR0 ;;
    DEC LR4 1 ; LD.MULT R0 LR1 {{cr.in0}} ;;
{% if n > 1 %}
{{label}}:
    MULT.EE LR12 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; INC LR4 1 ; ADD LR1 LR1 {{cr.stride}} ; LD.MULT R0 LR1 {{cr.in0}} ; BLT.S LR4 LR14 {{label}} ;;
{% endif %}
    MULT.EE LR12 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; INC LR4 1 ; ADD LR1 LR1 {{cr.stride}} ;;
    ACTIVATE.QUANTIZE identity {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    DEC LR2 1 ; SET LR13 CR0 ; SET LR7 CR0 ;;
batch:
    SET LR8 CR0 ; SET LR9 LR13 ; SET LR12 LR10 ;;
    SET LR11 LR9 ; SET LR5 CR0 ;;
channel:
    SET LR1 LR11 ; SET LR6 CR0 ;;
{% if in0_d1 >= 128 %}
    SET LR14 CR0 ;;
    INC LR14 126 ;;
chunk:
    {{ gather(128, 'gather_full', cr.full) }}
    INC LR6 1 ; BLT.S LR6 {{cr.chunks}} chunk ;;
{% endif %}
{% if in0_d1 % 128 %}
    SET LR14 CR0 ;;
    INC LR14 {{in0_d1 % 128 - 2 if in0_d1 % 128 > 1 else 0}} ;;
    {{ gather(in0_d1 % 128, 'gather_tail', cr.tail) }}
{% endif %}
    SET LR3 LR12 ; INC.MODP2 LR12 {{cr.step}} 7 ; ADD LR11 LR11 {{cr.step_rows}} ;;
    BGE.S LR12 LR3 no_carry ;;
    INC LR11 1 ;;
no_carry:
    INC LR5 1 ; INC LR8 1 ;;
    {% if in0_d2 > 32 %}
    SET LR3 CR0 ;;
    INC LR3 32 ;;
    BLT.S LR5 LR3 group_ok ;;
    SET LR5 CR0 ; ADD LR9 LR9 {{cr.group_rows}} ; SET LR12 LR10 ;;
    SET LR11 LR9 ;;
group_ok:
    {% endif %}
    BLT.S LR8 {{cr.rows}} channel ;;
    INC.MODP2 LR10 CR1 7 ; INC LR7 1 ;;
    BNZ LR10 batch_lane_ok ;;
    INC LR13 1 ;;
batch_lane_ok:
    BLT.S LR7 {{cr.batches}} batch ;;
    HALT ;;
{% endif %}
