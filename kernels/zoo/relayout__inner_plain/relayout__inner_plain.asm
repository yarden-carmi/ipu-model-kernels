{# Transpose channels and positions directly between the neighbours' layouts. #}
{% macro tile(count, ds, label, n) %}
    SET LR4 LR3 ; SET LR5 CR0 ; SET LR13 CR0 ; LD.MULT R0 LR3 {{cr.in0}} ;;
    DEC LR5 1 ;;
{% if n == 1 %}
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ADD LR4 LR4 {{cr.stride}} ; INC LR5 1 ;;
{% elif n <= 32 %}
{% for i in range(n) %}
{% if not loop.last %}
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ADD LR4 LR4 {{cr.stride}} ; INC LR5 1 ; LD.MULT R0 LR4 {{cr.in0}} ;;
{% else %}
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ADD LR4 LR4 {{cr.stride}} ; INC LR5 1 ;;
{% endif %}
{% endfor %}
{% else %}
{{label}}:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ADD LR4 LR4 {{cr.stride}} ; INC LR5 1 ; INC LR13 1 ; BLT.S LR13 {{count}} {{label}} ; LD.MULT R0 LR4 {{cr.in0}} ;;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR3 LR4 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR7 CR0 ; DEC LR2 1 ;;
batch_loop:
    SET LR6 CR0 ; SET LR9 CR0 ; SET LR10 LR8 ;;
channel_loop:
    SET LR3 LR10 ;;
{% if in0_d1 > 128 %}
{% if (in0_d1 - 1) // 128 <= 32 %}
{% for i in range((in0_d1 - 1) // 128) %}
    {{tile(cr.fullcount, cr.full, 'fullrow_' ~ i, 128)}}
{% endfor %}
{% else %}
    SET LR11 CR0 ;;
tile_loop:
    {{tile(cr.fullcount, cr.full, 'fullrow', 128)}}
    INC LR11 1 ; BLT.S LR11 {{cr.tiles}} tile_loop ;;
{% endif %}
{% endif %}
    {{tile(cr.tailcount, cr.tail, 'lastrow', (in0_d1 - 1) % 128 + 1)}}
    INC LR6 1 ; INC LR9 1 ; SET LR11 CR0 ;;
    INC LR11 128 ;;
    BLT.S LR6 LR11 no_carry ;;
    SET LR6 CR0 ; INC LR10 1 ;;
no_carry:
    BLT.S LR9 {{cr.spatial}} channel_loop ;;
    ADD LR8 LR8 {{cr.batchstride}} ; INC LR7 1 ; BLT.S LR7 {{cr.batches}} batch_loop ;;
    HALT ;;
