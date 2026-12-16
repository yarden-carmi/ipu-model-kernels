{% macro number(reg, value) %}
    SET {{reg}} CR0 ;;
    {% for bit in range(value.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
    {% if (value // 2**bit) % 2 %}INC {{reg}} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR9 CR0 ; SET LR14 CR0 ;;
    SET LR1 CR0 ; SET LR13 CR0 ;;
    {{number('LR12', k)}}
    {{number('LR15', 128)}}
    {% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR13 ;;
    INC LR13 1 ;;
    {% endfor %}
    {{number('LR8', m % (2 * in0_d2))}}
    {{number('LR13', (m // (2 * in0_d2)) * ((2 * in0_d2 + 127) // 128))}}
position:
    SET LR7 CR0 ; SET LR10 CR0 ;;
tile:
    {% if n >= 128 %}
    {{number('LR11', n // 128)}}
    BGE.S LR10 LR11 compute_tile ;;
    LD.MULT R0 LR14 {{cr.in1}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR9 ;;
    {{number('LR11', 2 * (k + 1))}}
    ADD LR7 LR7 LR11 ; INC LR14 1 ; INC LR9 1 ;;
    INC LR10 1 ; B tile ;;
compute_tile:
    {% endif %}
    {# Split the flat position into a packed input group and offset. #}
    SET LR4 CR0 ; SET LR5 LR1 ;;
group_start:
    BLT.S LR5 {{cr.group_size}} group_ready ;;
    SUB LR5 LR5 {{cr.group_size}} ;;
    INC LR4 {{(2 * in0_d2 + 127) // 128}} ;;
    B group_start ;;
group_ready:
    LD.MULT.CYCLIC LR7 {{cr.w}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{cr.w}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{cr.w}} LR0 ;;
    SET LR6 CR0 ;;
tap:
    SET LR2 LR4 ; SET LR3 LR5 ;;
lane_reduce:
    BLT.S LR3 LR15 lane_ready ;;
    DEC LR3 128 ; INC LR2 1 ; B lane_reduce ;;
lane_ready:
    LD.MULT R0 LR2 {{cr.in0}} ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{cr.w}} LR0 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{cr.w}} LR0 ;;
    {% set group = 2 * in0_d2 %}
    {% set stride = (group + 127) // 128 %}
    {% set whole = m // group * stride %}
    {% set rem = m % group %}
    {% if whole %}
    ADD LR4 LR4 LR13 ;;
    {% endif %}
    {% if rem %}
    ADD LR5 LR5 LR8 ;;
    BLT.S LR5 {{cr.group_size}} advanced ;;
    SUB LR5 LR5 {{cr.group_size}} ;;
    INC LR4 {{stride}} ;;
advanced:
    {% endif %}
    INC LR6 1 ;;
    BLT.S LR6 LR12 tap ;;
    SET LR2 CR0 ; LD.MULT R0 LR2 {{cr.neg}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.MAX ; SET LR3 CR1 ; LD.MULT R0 LR3 {{cr.neg}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR3 1 ; LD.MULT R0 LR3 {{cr.neg}} ; ACTIVATE.QUANTIZE generic {{cr.full}}.L {{cr.out_tail}}.H {{cr.tmp}} LR2 ;;
    {% for i in range(31) %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR2 1 ; ACTIVATE.QUANTIZE generic {{cr.full}}.L {{cr.out_tail}}.H {{cr.tmp}} LR2 ;;
    {% endfor %}
    INC LR3 1 ; SET LR2 CR0 ; LD.MULT R0 LR3 {{cr.neg}} ;;
    LD.MULT.CYCLIC LR2 {{cr.tmp}} LR0 ;;
    {% for i in range(32) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{cr.full}}.L {{cr.out_tail}}.H ; ACC.ADD{{'.FIRST' if loop.first else ''}} {% if not loop.last %}; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{cr.tmp}} LR0{% endif %} ;;
    {% endfor %}
    SET LR2 CR0 ;;
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.tmp}} LR2 ;;
    LD.MULT R0 LR2 {{cr.tmp}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_out0}}.L ; ACC.ADD.FIRST ;;
    {{number('LR11', (n + 127) // 128)}}
    BGE.S LR10 LR11 no_copy ;;
    LD.MULT R0 LR14 {{cr.in1}} ;;
    INC LR14 1 ;;
    {% if n % 128 %}
    DEC LR11 1 ;;
    BNE LR10 LR11 copy_full ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD.FIRST ;;
    SET LR2 CR1 ;;
    ACTIVATE.QUANTIZE identity {{cr.full}}.H {{cr.qf_in1}}.L {{cr.tmp}} LR2 ;;
    SET LR2 CR0 ; LD.MULT R0 LR2 {{cr.tmp}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_out0}}.L ; ACC.ADD.FIRST ;;
    SET LR2 CR1 ; LD.MULT R0 LR2 {{cr.tmp}} ;;
copy_full:
    {% endif %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ;;
no_copy:
    {{number('LR11', (2*n + 127) // 128 - 1)}}
    BEQ LR10 LR11 last_tile ;;
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR9 ;;
    INC LR9 1 ; INC LR10 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE identity {{cr.out_tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR9 ;;
    INC LR9 1 ; INC LR1 1 ;;
    BLT.S LR1 {{cr.mval}} position ;;
    HALT ;;
