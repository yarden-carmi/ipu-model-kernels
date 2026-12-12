{% set full = cr.masks ~ '.L' %}
{% set one = cr.masks ~ '.H' %}
{% set qx = cr.qf_in0 ~ '.L' %}
{% set qb = cr.qf_in1 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set blocks = (in0_d2 + 127) // 128 %}
{% set pitch = (28 * in1_d3 + 127) // 128 %}
{% macro init(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% if value <= 128 %}
    INC {{ reg }} {{ value }} ;;
    {% else %}
    {% for bit in range(30, -1, -1) if value >= 2 ** bit %}
    {% if value >= 2 ** (bit + 1) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
    {% endif %}
    {% if (value // (2 ** bit)) % 2 %}
    INC {{ reg }} 1 ;;
    {% endif %}
    {% endfor %}
    {% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR15 {{ lr.unit_row }} ;;
predicate:
    # Retain the starter's sign-independent nonzero gate, normalized to 1.
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ full }} {{ qx }} ; ACC.SUB.FIRST ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ full }} {{ qx }} ; ACC.MAX ;;
    ACTIVATE.QUANTIZE relu6 {{ full }} {{ qx }} {{ cr.gate }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.gate }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.SUB.FIRST ; LD.MULT R0 LR15 {{ cr.a }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.MAX ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qx }} {{ cr.gate }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.gate }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.SUB.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qx }} {{ cr.pred_in }} LR1 ;;
    INC LR1 1 ;;
    BLT.S LR1 {{ lr.select_rows }} predicate ;;

{% macro walk(tag, predicate_pass) %}
    {% set stride = blocks if predicate_pass else in0_d2 %}
    SET LR1 CR0 ; SET LR5 CR0 ;;
    {{ init('LR12', stride) }}
    {{ init('LR15', out0_d0) }}
    {% if predicate_pass %}
    {{ init('LR14', 128) }}
    {% else %}
    SET LR10 CR0 ; SET LR11 CR0 ;;
    ADDBI LRD10 64 ;;
    ADDBI LRD10 64 ;;
    SET LR14 LR10 ;;
    {% endif %}
{{ tag }}_group:
    {{ init('LR6', 224 * stride) }}
    {{ init('LR7', in0_d1 * stride) }}
    ADD LR6 LR6 LR5 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ;;
    BLT.S LR6 LR7 {{ tag }}_column ;;
    SET LR6 LR7 ;;
{{ tag }}_column:
    {{ init('LR13', (224 * out0_d0 + 127) // 128) }}
    ADD LR13 LR13 LR1 ; SET LR7 LR5 ; SET LR9 CR0 ;;
    {% if predicate_pass %}
    ADD LR8 LR7 LR3 ;;
    {% else %}
    ADD LR8 LR7 LR4 ;;
    {% endif %}
{{ tag }}_row:
    SET LR10 CR0 ; SET LR11 CR0 ;;
    {% if predicate_pass %}
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qx }} ; ACC.ADD.FIRST ;;
    {% else %}
    {{ init('LR2', ((out0_d1 + 223) // 224) * out0_d2 * ((224 * out0_d0 + 127) // 128)) }}
    LD.MULT R0 LR2 {{ cr.a }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.SUB.FIRST ; LD.MULT R0 LR1 {{ cr.pred_out }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qb }} {{ cr.gate }} LR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qb }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    {% endif %}
{{ tag }}_lane:
    {% if predicate_pass %}
    LD.MULT R0 LR8 {{ cr.pred_in }} ;;
    MULT.EE LR2 CR1 0 LR0 {{ one }} {{ qx }} ; AGG.SUM.FIRST LR10 {{ one }} ;;
    INC LR10 1 ;;
    {% else %}
    # Turn the merge view's flat ordinal into a packed source row and lane.
    SET LR2 LR8 ; SET LR3 CR0 ;;
{{ tag }}_spatial:
    BLT.S LR2 {{ cr.spatial }} {{ tag }}_pack ;;
    SUB LR2 LR2 {{ cr.spatial }} ; ADD LR3 LR3 {{ cr.pack_info }}.L ; BEQ CR0 CR0 {{ tag }}_spatial ;;
{{ tag }}_pack:
    SET LR0 {{ cr.pack_info }}.H ;;
    BLT.S LR2 LR0 {{ tag }}_physical ;;
    SUB LR2 LR2 LR0 ;;
    {% if pitch <= 128 %}
    INC LR3 {{ pitch }} ; BEQ CR0 CR0 {{ tag }}_pack ;;
    {% else %}
    {% for i in range((pitch + 127) // 128) %}
    INC LR3 {{ [128, pitch - i * 128] | min }} ;;
    {% endfor %}
    BEQ CR0 CR0 {{ tag }}_pack ;;
    {% endif %}
{{ tag }}_physical:
    SET LR0 CR0 ;;
    INC LR0 128 ;;
{{ tag }}_physical_loop:
    BLT.S LR2 LR0 {{ tag }}_sample ;;
    DEC LR2 128 ; INC LR3 1 ; BEQ CR0 CR0 {{ tag }}_physical_loop ;;
{{ tag }}_sample:
    SET LR0 CR0 ; LD.MULT R0 LR3 {{ cr.in1 }} ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ full }} {{ qb }} ; ACC.RESHAPE LRD10 LRD10 7 ;;
    ADDBI LRD10 1 ;;
    {% endif %}
    {% if out0_d0 > 1 %}
    INC LR9 1 ;;
    BEQ LR9 LR15 {{ tag }}_next_height ;;
    {% if predicate_pass %}
    {{ init('LR11', in0_d1 * stride) }}
    ADD LR8 LR8 LR11 ; BEQ CR0 CR0 {{ tag }}_check ;;
    {% else %}
    {{ init('LR2', in0_d1 * stride) }}
    ADD LR8 LR8 LR2 ; BEQ CR0 CR0 {{ tag }}_check ;;
    {% endif %}
{{ tag }}_next_height:
    SET LR9 CR0 ;;
    {% endif %}
    ADD LR7 LR7 LR12 ;;
    {% if predicate_pass %}
    ADD LR8 LR7 LR3 ; BEQ LR7 LR6 {{ tag }}_store ;;
    {% else %}
    ADD LR8 LR7 LR4 ; BEQ LR7 LR6 {{ tag }}_store ;;
    {% endif %}
{{ tag }}_check:
    BNE LR10 LR14 {{ tag }}_lane ;;
{{ tag }}_store:
    {% if predicate_pass %}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qx }} {{ cr.pred_out }} LR1 ;;
    {% else %}
    LD.MULT.CYCLIC LR1 {{ cr.pred_out }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.a }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qx }} ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR1 ;;
    {% endif %}
    INC LR1 1 ; BNE LR7 LR6 {{ tag }}_row ;;
    BEQ LR1 LR13 {{ tag }}_column_done ;;
{{ tag }}_pad:
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qx }} ; ACC.ADD.FIRST ;;
    {% if predicate_pass %}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qx }} {{ cr.pred_out }} LR1 ;;
    {% else %}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qo }} {{ cr.out0 }} LR1 ;;
    {% endif %}
    INC LR1 1 ;;
    BNE LR1 LR13 {{ tag }}_pad ;;
{{ tag }}_column_done:
    INC LR4 1 ;;
    {{ init('LR13', in0_d2) }}
    BEQ LR4 LR13 {{ tag }}_group_done ;;
    {% if out0_d1 > 224 %}
    {{ init('LR13', ((out0_d1 - 1) // 224) * ((224 * out0_d0 + 127) // 128)) }}
    ADD LR1 LR1 LR13 ;;
    {% endif %}
    {% if predicate_pass %}
    INC.MODP2 LR2 CR1 7 ;;
    BNE LR2 CR0 {{ tag }}_column ;;
    INC LR3 1 ;;
    {% endif %}
    BEQ CR0 CR0 {{ tag }}_column ;;
{{ tag }}_group_done:
    {% if out0_d1 > 224 %}
    {{ init('LR13', (in0_d2 - 1) * ((out0_d1 + 223) // 224) * ((224 * out0_d0 + 127) // 128)) }}
    SUB LR1 LR1 LR13 ;;
    {% endif %}
    {{ init('LR7', in0_d1 * stride) }}
    SET LR5 LR6 ; BLT.S LR6 LR7 {{ tag }}_group ;;
{% endmacro %}

    {{ walk('gate', true) }}
    {{ walk('select', false) }}
    HALT ;;
