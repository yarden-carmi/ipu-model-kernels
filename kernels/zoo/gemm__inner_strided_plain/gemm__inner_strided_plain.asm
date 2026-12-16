{% macro number(reg, value) %}
    SET {{reg}} CR0 ;;
    {% for bit in range(value.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
    {% if (value // 2**bit) % 2 %}INC {{reg}} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 {{cr.m}} ;;
    DEC LR5 1 ;;
row:
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
    {{number('LR6', (n + 127) // 128)}}
tile:
    SET LR2 LR8 ; SET LR7 LR10 ;;
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    {{number('LR9', k)}}
    {% if (m // 128) // ((k + 127) // 128) and not (m // 128) % ((k + 127) // 128) %}
    {{number('LR13', ((m // 128) // ((k + 127) // 128)) * (((in0_d2 + 127) // 128) + 4))}}
    {% endif %}
    {% if (m // 128) // ((k + 127) // 128) and (m // 128) % ((k + 127) // 128) == 0 and k > 1 %}
    SUB LR2 LR2 LR13 ;;
    DEC LR9 1 ; LD.MULT R0 LR2 {{cr.in0}} ; ADD LR2 LR2 LR13 ;;
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
fast_scalar:
    MULT.RC.VE LR0 LR11 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT R0 LR2 {{cr.in0}} ; ADD LR2 LR2 LR13 ; DEC LR9 1 ;;
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; BNE LR9 CR0 fast_scalar ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ;;
    {% else %}
scalar:
    LD.MULT R0 LR2 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; DEC LR9 1 ;;
    {% if (m // 128) // ((k + 127) // 128) %}
    {% if (m // 128) % ((k + 127) // 128) %}
    {{number('LR13', ((m // 128) // ((k + 127) // 128)) * (((in0_d2 + 127) // 128) + 4))}}
    {% endif %}
    ADD LR2 LR2 LR13 ;;
    {% endif %}
    {% if (m // 128) % ((k + 127) // 128) %}
    {{number('LR13', (m // 128) % ((k + 127) // 128))}}
    ADD LR2 LR2 LR13 ; ADD LR7 LR7 LR13 ;;
    {{number('LR13', (k + 127) // 128)}}
    BLT.S LR7 LR13 nowrap ;;
    SUB LR7 LR7 LR13 ; INC LR2 4 ;;
nowrap:
    {% endif %}
    BNE LR9 CR0 scalar ;;
    {% endif %}
    DEC LR6 1 ;;
    BEQ LR6 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ;;
    INC LR11 1 ; DEC LR12 1 ;;
    {{number('LR13', 128)}}
    BLT.S LR11 LR13 next_row ;;
    SET LR11 CR0 ; INC LR8 1 ; INC LR10 1 ;;
    {{number('LR13', (k + 127) // 128)}}
    BLT.S LR10 LR13 next_row ;;
    SET LR10 CR0 ; INC LR8 4 ;;
next_row:
    BNE LR12 CR0 row ;;
    HALT ;;
