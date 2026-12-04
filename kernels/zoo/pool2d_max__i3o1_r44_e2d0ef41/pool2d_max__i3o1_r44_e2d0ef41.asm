{% macro red(index, first, count) %}
    MULT.RC.VE {{ index }} CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR4 {{ count }}.L
{% endmacro %}
{% if k == 3 and padding == 1 and stride == 2 and in0_d2 % 2 == 0 and in0_d3 % 2 == 0 and out0_d3 > 1 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.slot128 }} ; SET LR8 CR0 ; SET LR7 CR0 ;;
    ADD LR9 LR3 LR3 ;;
row3:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    BEQ LR8 CR0 top_row ;;
    INC LR1 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR3 ;;
    INC LR1 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR9 ;;
    B loaded3 ;;
top_row:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR3 ;;
    INC LR1 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR9 ;;
loaded3:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 LR3 ;;
    {{ red('LR5', true, cr.pair) }} ;;
    {{ red('LR6', false, cr.pair) }} ; ADD LR10 LR9 LR5 ;;
    {{ red('LR10', false, cr.pair) }} ;;
    INC LR5 1 ; INC LR6 1 ;;
pixel3:
    {{ red('LR5', true, cr.triple) }} ; INC LR4 1 ;;
    {{ red('LR6', false, cr.triple) }} ; ADD LR10 LR9 LR5 ;;
    {{ red('LR10', false, cr.triple) }} ; INC LR5 2 ; INC LR6 2 ; BLT.S LR4 {{ cr.last_x }} pixel3 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR8 1 ;;
    BEQ LR8 {{ cr.out0_d2 }} next_plane ;;
    BEQ LR8 CR1 first_row ;;
    INC LR7 2 ;;
    SET LR1 LR7 ; B row3 ;;
first_row:
    INC LR7 1 ;;
    SET LR1 LR7 ; B row3 ;;
next_plane:
    SET LR8 CR0 ; INC LR7 3 ;;
    SET LR1 LR7 ;;
    BLT.S LR2 {{ cr.rows }} row3 ;;
    HALT ;;
{% elif k == 2 and padding == 0 and stride == 2 and in0_d2 % 2 == 0 and act_out0 | default('identity') == 'identity' %}
{% macro max2(index, first=false) %}
    MULT.RC.VE {{ index }} CR1 0 LR0 {{ cr.wide }}.L {{ cr.qf_in0 }}.L ; ACC.MAX{{ '.FIRST' if first else '' }}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.slot128 }} ; SET LR4 CR1 ; SET LR6 CR1 ;;
    ADD LR5 LR3 CR1 ;;
row2:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    {{ max2('LR0', true) }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR3 ;;
    {{ max2('LR4') }} ; INC LR1 2 ; INC LR6 2 ;;
    {{ max2('LR3') }} ;;
    {{ max2('LR5') }} ; ACTIVATE.QUANTIZE identity {{ cr.wide }}.L {{ cr.qf_in0 }}.L {{ cr.stage }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.stage }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.wide }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 on off LR0 ; ACTIVATE.QUANTIZE identity {{ cr.valid }}.L {{ cr.qf_in0 }}.L {{ cr.pooled }} LR2 ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.rows }} row2 ;;
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR15 {{ cr.groups }} ;;
transpose_group:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR9 CR0 ;;
transpose_pixel:
    SUB LR1 LR8 LR15 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.pooled }} LR11 ; ADD LR1 LR1 LR15 ; SET LR10 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR1 {{ cr.pooled }} LR11 ; ADD LR1 LR1 LR15 ; INC LR10 1 ;;
{% if out0_d1 > 1 %}
transpose_channel:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR1 {{ cr.pooled }} LR11 ; ADD LR1 LR1 LR15 ; ADDBI LRD6 1 ; INC LR10 1 ; BLT.S LR10 {{ cr.channel_last }} transpose_channel ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{ cr.channel_valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADDBI LRD4 1 ; INC LR9 1 ;;
    INC LR2 1 ; BLT.S LR9 {{ cr.width }} transpose_pixel ;;
    INC LR8 1 ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.groups }} transpose_group ;;
    HALT ;;
{% else %}
{% set counts = [cr.single, cr.pair, cr.triple] %}
{% set slots = ['LR0', 'LR3', 'LR9'] %}
{% macro pixel(n) %}
    {{ red('LR5', true, counts[n-1]) }} ; ADD LR6 LR3 LR5 ;;
    {{ red('LR6', false, counts[n-1]) }}{% if k == 3 %} ; ADD LR10 LR9 LR5{% endif %} ;;
{% if k == 3 %}
    {{ red('LR10', false, counts[n-1]) }} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR3 {{ cr.slot128 }} ;;
    ADD LR9 LR3 LR3 ;;
plane:
    SET LR1 LR8 ; SET LR7 LR8 ; SET LR11 CR0 ;;
    ADD LR7 LR7 LR14{% if padding %} ; DEC LR1 1{% endif %} ;;
    DEC LR7 1 ;;
row_generic:
    SET LR12 LR1 ;;
{% for slot in slots[:k] %}
    SET LR10 LR12 ;;
    BGE.S LR12 LR8 lower_ok{{ loop.index }} ;;
    SET LR10 LR8 ;;
lower_ok{{ loop.index }}:
    BLT.S LR12 LR7 upper_ok{{ loop.index }} ;;
    SET LR10 LR7 ;;
upper_ok{{ loop.index }}:
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} {{ slot }} ; INC LR12 1 ;;
{% endfor %}
    SET LR4 CR0 ; SET LR5 CR0 ;;
    {{ pixel([k-padding, in0_d3] | min) }}
{% if out0_d3 > 1 %}
    INC LR4 1 ; INC LR5 {{ stride - padding }} ;;
{% if out0_d3 > 2 %}
interior:
    {{ pixel(k) }}
    INC LR4 1 ; INC LR5 {{ stride }} ;;
    BLT.S LR4 {{ cr.last_x }} interior ;;
{% endif %}
    {{ pixel([k, in0_d3 - ((out0_d3-1)*stride - padding)] | min) }}
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR11 1 ; INC LR1 {{ stride }} ;;
    BLT.S LR11 {{ cr.out0_d2 }} row_generic ;;
    ADD LR8 LR8 LR14 ; BLT.S LR2 {{ cr.rows }} plane ;;
    HALT ;;
{% endif %}
