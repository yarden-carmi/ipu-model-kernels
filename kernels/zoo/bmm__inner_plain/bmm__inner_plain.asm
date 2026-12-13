{# Reduce each stored RHS row into one output lane. #}
{% macro columns(tag, half, first) %}
{{ tag }}:
    SET LR7 CR0 ; SET LR8 LR12 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    DEC LR7 1 ; LD.MULT R0 LR8 {{ cr.in1 }} ;;
{{ tag }}_loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR7 {{ cr.widths }}.{{ half }} ; INC LR7 1 ; LD.MULT R0 LR8 {{ cr.in1 }} ; ADD LR8 LR8 {{ cr.achunks }} ; BLT.S LR7 LR15 {{ tag }}_loop ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR7 {{ cr.widths }}.{{ half }} ; INC LR7 1 ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SET LR14 {{ cr.groups }} ; SET LR0 CR0 ; DEC LR4 1 ;;
batch:
    SET LR13 {{ cr.m }} ;;
row:
    SET LR11 CR0 ; SET LR12 LR2 ;;
tile:
    SET LR15 CR0 ;;
    INC LR15 125 ;;
{% if n % 128 %}
    {% if n > 128 %}SET LR6 {{ cr.nlast }} ; BNE LR11 LR6 full_tile ;{% endif %}
    SET LR15 CR0 ;;
    INC LR15 {{ (n - 1) % 128 }} ; DEC LR15 1 ;;
{% if n > 128 %}full_tile:{% endif %}
{% endif %}
    SET LR3 LR1 ; SET LR5 {{ cr.achunks }} ;;
{% if k > 128 %}
    {{ columns('first_full', 'L', true) }}
    INC LR3 1 ; INC LR12 1 ; DEC LR5 1 ;;
    BEQ LR5 CR1 last_more ;;
    {{ columns('more_full', 'L', false) }}
    INC LR3 1 ; INC LR12 1 ; DEC LR5 1 ; BNE LR5 CR1 more_full ;;
    {{ columns('last_more', 'H', false) }}
    SUB LR12 LR12 {{ cr.achunks }} ; INC LR12 1 ;;
{% else %}
    {{ columns('first_tail', 'H', true) }}
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if n % 128 %}{{ cr.ntail }}.L{% else %}{{ cr.full }}.L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR11 1 ; ADD LR12 LR12 {{ cr.tile_step }} ; BLT.S LR11 {{ cr.nlast }} tile ;;
    ADD LR1 LR1 {{ cr.achunks }} ; DEC LR13 1 ; BNE LR13 CR1 row ;;
    ADD LR2 LR2 {{ cr.rhsbatch }} ; DEC LR14 1 ; BNE LR14 CR1 batch ;;
    HALT ;;
