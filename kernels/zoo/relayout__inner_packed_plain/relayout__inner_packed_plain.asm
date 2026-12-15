{# Each packed pair starts at a fresh row. #}
{% macro advance(label) %}
    ADD LR6 LR6 {{cr.plane}} ;;
{% endmacro %}
{% macro gather(label, count, ds) %}
{% if count == 1 %}
    LD.MULT R0 LR6 {{cr.in0}} ;;
    MULT.EE LR0 CR1 0 LR9 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR9 {{cr.one}}.L ;;
    ACTIVATE.QUANTIZE identity {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% else %}
    SET LR7 CR0 ; LD.MULT R0 LR6 {{cr.in0}} ;;
    DEC LR7 1 ;;
{% if count > 1 and count <= 32 %}
{% for i in range(count - 1) %}
    MULT.EE LR0 CR1 0 LR9 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.plane}} ; INC LR7 1 ;;
{% endfor %}
{% elif count > 1 %}
{{label}}:
    MULT.EE LR0 CR1 0 LR9 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.plane}} ; INC LR7 1 ; BLT.S LR7 {{ 'LR11' if count == 128 else lr.tail_limit }} {{label}} ;;
{% endif %}
    MULT.EE LR0 CR1 0 LR9 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE identity {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endif %}
{% endmacro %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SET LR9 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    DEC LR1 1 ; INC LR11 125 ;;
batch:
    SET LR8 LR12 ; SET LR4 CR0 ; SET LR13 CR0 ;;
{% if in0_d2 // 2 > 0 %}
    SET LR2 CR0 ;;
pair:
    SET LR13 CR0 ; SET LR4 CR0 ;;
pixel:
    SET LR6 LR8 ; SET LR0 LR4 ;;
{% if in0_d1 // 128 > 0 %}
    SET LR10 CR0 ;;
tile:
    {{gather('full_channel', 128, cr.full)}}
{% if in0_d1 > 128 %}
    {{advance('full_last_next')}}
{% endif %}
    INC LR10 1 ; BLT.S LR10 {{cr.tile_count}} tile ;;
{% endif %}
{% if in0_d1 % 128 > 0 %}
    {{gather('tail_channel', in0_d1 % 128, cr.tail)}}
{% endif %}
    INC.MODP2 LR4 CR1 7 ; INC LR13 1 ;;
    BNE LR4 CR0 pixel_next ;;
    INC LR8 1 ;;
pixel_next:
    BLT.S LR13 {{cr.pixel_limit}} pixel ;;
    ADD LR8 LR8 {{cr.pair_rows}} ; INC LR2 1 ; BLT.S LR2 {{lr.pair_limit}} pair ;;
{% endif %}
{% if in0_d2 % 2 > 0 %}
    SET LR13 CR0 ; SET LR4 CR0 ;;
odd_pixel:
    SET LR6 LR8 ; SET LR0 LR4 ;;
{% if in0_d1 // 128 > 0 %}
    SET LR10 CR0 ;;
odd_tile:
    {{gather('odd_full_channel', 128, cr.full)}}
{% if in0_d1 > 128 %}
    {{advance('odd_full_last_next')}}
{% endif %}
    INC LR10 1 ; BLT.S LR10 {{cr.tile_count}} odd_tile ;;
{% endif %}
{% if in0_d1 % 128 > 0 %}
    {{gather('odd_tail_channel', in0_d1 % 128, cr.tail)}}
{% endif %}
    INC.MODP2 LR4 CR1 7 ; INC LR13 1 ;;
    BNE LR4 CR0 odd_pixel_next ;;
    INC LR8 1 ;;
odd_pixel_next:
    BLT.S LR13 {{lr.odd_limit}} odd_pixel ;;
{% endif %}
    ADD LR12 LR12 {{cr.batch_rows}} ; BLT.S LR12 {{lr.batch_limit}} batch ;;
    HALT ;;
