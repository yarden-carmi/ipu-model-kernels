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
    {{number('LR8', m)}}
    {{number('LR13', in0_d1 * in0_d2)}}
    {{number('LR15', in0_d2)}}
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
    {% if in0_d0 == 4 %}
    SET LR4 CR0 ; SET LR8 CR0 ; SET LR15 CR0 ;;
    SET LR13 LR1 ;;
init_normalize:
    {{number('LR0', in0_d2)}}
    BLT.S LR13 LR0 init_ready ;;
    SUB LR13 LR13 LR0 ; INC LR8 1 ;;
    {{number('LR0', (in0_d2 + 31) // 32)}}
    ADD LR4 LR4 LR0 ;;
    {{number('LR0', in0_d1)}}
    BLT.S LR8 LR0 init_normalize ;;
    SET LR8 CR0 ; SET LR4 CR0 ; INC LR15 1 ; B init_normalize ;;
init_ready:
    {% else %}
    SET LR4 LR1 ;;
    {% endif %}
    SET LR0 CR0 ; LD.MULT.CYCLIC LR7 {{cr.w}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{cr.w}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{cr.w}} LR0 ;;
    SET LR6 CR0 ;;
tap:
    {% if in0_d0 == 4 %}
    SET LR5 LR13 ; SET LR2 LR4 ;;
    {% for bit in range(((in0_d2 - 1) // 32).bit_length() - 1, -1, -1) %}
    {% if loop.first %}{{number('LR0', 32 * 2**bit)}}{% else %}DEC LR0 {{32 * 2**bit}} ;;{% endif %}
    BLT.S LR5 LR0 fast_pack_skip_{{bit}} ;;
    SUB LR5 LR5 LR0 ; INC LR2 {{2**bit}} ;;
fast_pack_skip_{{bit}}:
    {% endfor %}
    ADD LR3 LR5 LR5 ;;
    ADD LR3 LR3 LR3 ;;
    ADD LR3 LR3 LR15 ;;
    {% else %}
    SET LR5 LR4 ; SET LR3 CR0 ;;
divide_d0:
    BLT.S LR5 LR13 divided_d0 ;;
    SUB LR5 LR5 LR13 ; INC LR3 1 ; B divide_d0 ;;
divided_d0:
    SET LR11 CR0 ;;
    {% set pack = 32 if in0_d0 <= 4 else (128 // in0_d0 if in0_d0 <= 128 else 1) %}
    {% set rowstride = (in0_d2 + pack - 1) // pack %}
    {% for bit in range((in0_d1 - 1).bit_length() - 1, -1, -1) %}
    {{number('LR0', in0_d2 * 2**bit)}}
    BLT.S LR5 LR0 d1_skip_{{bit}} ;;
    SUB LR5 LR5 LR0 ;;
    {{number('LR0', rowstride * 2**bit)}}
    ADD LR11 LR11 LR0 ;;
d1_skip_{{bit}}:
    {% endfor %}
    {% for bit in range(((in0_d2 - 1) // pack).bit_length() - 1, -1, -1) %}
    {{number('LR0', pack * 2**bit)}}
    BLT.S LR5 LR0 pack_skip_{{bit}} ;;
    SUB LR5 LR5 LR0 ;;
    {{number('LR0', 2**bit)}}
    ADD LR11 LR11 LR0 ;;
pack_skip_{{bit}}:
    {% endfor %}
    SET LR2 LR5 ;;
    {{number('LR0', in0_d0)}}
multiply_lane:
    ADD LR3 LR3 LR2 ; DEC LR0 1 ; BNE LR0 CR0 multiply_lane ;;
    SET LR2 LR11 ;;
    {% endif %}
    SET LR0 CR0 ; LD.MULT R0 LR2 {{cr.in0}} ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{cr.w}} LR0 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{cr.w}} LR0 ;;
    {% if in0_d0 == 4 %}
    {% if m % in0_d2 <= 127 and m // in0_d2 <= 127 and (m // in0_d2) * ((in0_d2 + 31) // 32) <= 127 %}
    INC LR13 {{m % in0_d2}} ; INC LR8 {{m // in0_d2}} ; INC LR4 {{(m // in0_d2) * ((in0_d2 + 31) // 32)}} ;;
    {% else %}
    {{number('LR0', m % in0_d2)}} ADD LR13 LR13 LR0 ;;
    {{number('LR0', m // in0_d2)}} ADD LR8 LR8 LR0 ;;
    {{number('LR0', (m // in0_d2) * ((in0_d2 + 31) // 32))}} ADD LR4 LR4 LR0 ;;
    {% endif %}
tap_normalize:
    BLT.S LR13 {{cr.group_size}}.L tap_normalized ;;
    SUB LR13 LR13 {{cr.group_size}}.L ; INC LR8 1 ;;
    {{number('LR0', (in0_d2 + 31) // 32)}}
    ADD LR4 LR4 LR0 ;;
tap_normalized:
    BLT.S LR8 {{cr.group_size}}.H tap_wrap_done ;;
    SUB LR8 LR8 {{cr.group_size}}.H ; INC LR15 1 ;;
    {{number('LR0', in0_d1 * ((in0_d2 + 31) // 32))}}
    SUB LR4 LR4 LR0 ; B tap_normalized ;;
tap_wrap_done:
    {% else %}
    ADD LR4 LR4 LR8 ;;
    {% endif %}
    INC LR6 1 ;;
    BLT.S LR6 LR12 tap ;;
    SET LR0 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR2 {{cr.neg}} ;;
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
