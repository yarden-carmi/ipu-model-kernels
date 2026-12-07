    SET LR0 CR0 ; SET LR1 CR0 ; SET LR15 CR0 ;;
    SET LR12 CR0 ; SET LR13 CR0 ;;
    INC LR12 128 ;;
channel:
    SET LR14 CR0 ; SET LR1 LR13 ;;
row:
    SET LR10 CR0 ; SET LR11 {{ cr.end0 }} ;;
    DEC LR10 1 ;;
segment:
    ADD LR2 LR0 {{ cr.width }} ; SET LR8 CR0 ; SET LR9 LR12 ;;
    SET LR6 CR1 ; SET LR7 LR12 ;;
    DEC LR7 1 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    LD.MULT R1 LR2 {{ cr.in0 }} ;;
{% macro pixel(branch) %}
    MULT.EE LR8 CR1 0 LR15 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR10 {{ cr.one }}.L ; INC LR10 1 ; INC LR7 2 ;;
    MULT.EE LR6 CR1 0 LR15 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR10 {{ cr.one }}.L ; INC LR8 2 ;;
    MULT.EE LR9 CR1 0 LR15 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR10 {{ cr.one }}.L ; INC LR6 2 ;;
    MULT.EE LR7 CR1 0 LR15 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR10 {{ cr.one }}.L ; INC LR9 2 {% if branch %}; BLT.S LR10 LR11 pixel{% endif %} ;;
{% endmacro %}
{% if out0_d3 <= 32 %}
{% for i in range(out0_d3) %}{{ pixel(false) }}{% endfor %}
{% else %}
pixel:
{{ pixel(true) }}
{% endif %}
    BGE.S LR10 {{ cr.ow_last }} row_done ;;
    INC LR0 1 ; SET LR11 {{ cr.ow_last }} ; BEQ LR15 LR15 segment ;;
row_done:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    SET LR0 LR2 ; ADD LR1 LR1 {{ cr.channels_count }} ; INC LR14 1 ;;
    INC LR0 1 ; BLT.S LR14 {{ cr.rows_count }} row ;;
    INC LR13 1 ;;
    BLT.S LR13 {{ cr.channels_count }} channel ;;
    HALT ;;
