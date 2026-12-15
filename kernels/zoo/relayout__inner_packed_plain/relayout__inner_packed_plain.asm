{# Traverse the output in N,W,H order and gather each channel from its input plane. #}
{% set pack = [in0_d2, [1, 128 // in0_d1]|max]|min %}
{% macro adjust(reg, n) %}
{% for i in range(0, n, 255) %}
    INC {{reg}} {{[255,n-i]|min}} ;;
{% endfor %}
{% endmacro %}
{% macro slots(label, count, ds) %}
    SET LR7 CR0 ; SET LR8 CR0 ;;
    DEC LR7 1 ;;
{{label}}_slot:
    SET LR0 LR4 ; SET LR6 LR5 ;;
    BEQ LR12 CR0 {{label}}_even ;;
    {{adjust('LR6', in0_d3 // 128)}}
    {{adjust('LR0', in0_d3 % 128)}}
    SET LR14 LR0 ;;
    DEC LR14 128 ;;
    BLT.S LR14 CR0 {{label}}_even ;;
    DEC LR0 128 ; INC LR6 1 ;;
{{label}}_even:
{% if in0_d1 > 128 %}
    SET LR8 CR0 ; SET LR13 CR0 ;;
    {{adjust('LR13', in0_d1 // 128 - 1)}}
{{label}}_tile:
    SET LR7 CR0 ; SET LR14 CR0 ; LD.MULT R0 LR6 {{cr.in0}} ;;
    DEC LR7 1 ;;
{{label}}_tile_channel:
    MULT.EE LR0 CR1 0 LR15 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.plane}} ; INC LR7 1 ; INC LR14 1 ; BLT.S LR14 {{cr.channels_end}} {{label}}_tile_channel ;;
    MULT.EE LR0 CR1 0 LR15 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE identity {{cr.full_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; ADD LR6 LR6 {{cr.plane}} ; INC LR8 1 ; BLT.S LR8 LR13 {{label}}_tile ;;
{% if in0_d1 % 128 %}
    SET LR7 CR0 ; SET LR14 CR0 ; SET LR13 CR0 ; LD.MULT R0 LR6 {{cr.in0}} ;;
    DEC LR7 1 ;;
{% if in0_d1 % 128 > 1 %}
    {{adjust('LR13', in0_d1 % 128 - 2)}}
{{label}}_tile_tail:
    MULT.EE LR0 CR1 0 LR15 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.plane}} ; INC LR7 1 ; INC LR14 1 ; BLT.S LR14 LR13 {{label}}_tile_tail ;;
{% endif %}
    MULT.EE LR0 CR1 0 LR15 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE identity {{cr.tail_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endif %}
    SET LR8 CR0 ; SET LR13 CR0 ;;
{% else %}
    SET LR14 CR0 ; LD.MULT R0 LR6 {{cr.in0}} ;;
{% if 1 < in0_d1 <= 32 %}
{% for i in range(in0_d1 - 1) %}
    MULT.EE LR0 CR1 0 LR15 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.plane}} ; INC LR7 1 ;;
{% endfor %}
{% elif in0_d1 > 1 %}
{{label}}_channel:
    MULT.EE LR0 CR1 0 LR15 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.plane}} ; INC LR7 1 ; INC LR14 1 ; BLT.S LR14 {{cr.channels_end}} {{label}}_channel ;;
{% endif %}
    MULT.EE LR0 CR1 0 LR15 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ;;
{% endif %}
    BNE LR12 CR0 {{label}}_odd_done ;;
    INC LR12 1 ; BEQ CR0 CR0 {{label}}_slot_done ;;
{{label}}_odd_done:
    SET LR12 CR0 ; ADD LR5 LR5 {{cr.pair_rows}} ;;
{{label}}_slot_done:
    INC LR8 1 ; BLT.S LR8 {{ 'LR13' }} {{label}}_slot ;;
{% if in0_d1 <= 128 %}
    ACTIVATE.QUANTIZE identity {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endif %}
{% endmacro %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR11 CR0 ;;
    DEC LR1 1 ; SET LR15 CR0 ;;
batch:
    SET LR3 LR2 ; SET LR4 CR0 ; SET LR9 CR0 ;;
width:
    SET LR5 LR3 ; SET LR12 CR0 ; SET LR10 CR0 ;;
{% if in0_d2 // pack %}
    SET LR13 CR0 ;;
    {{adjust('LR13', pack - 1)}}
group:
    {{slots('full', pack, cr.full_ds)}}
    INC LR10 1 ; BLT.S LR10 {{cr.groups_end}} group ;;
{% endif %}
{% if in0_d2 % pack %}
    SET LR13 CR0 ;;
    {{adjust('LR13', in0_d2 % pack - 1)}}
    {{slots('tail', in0_d2 % pack, cr.tail_ds)}}
{% endif %}
    INC.MODP2 LR4 CR1 7 ; INC LR9 1 ;;
    BNE LR4 CR0 width_no_carry ;;
    INC LR3 1 ;;
width_no_carry:
    BLT.S LR9 {{cr.width_end}} width ;;
    ADD LR2 LR2 {{cr.batch_rows}} ; INC LR11 1 ; BLT.S LR11 {{cr.batch_end}} batch ;;
    HALT ;;
