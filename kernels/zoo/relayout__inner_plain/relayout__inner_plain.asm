{% macro group(n, name, half) %}
    SET LR7 CR0 ;;
    DEC LR7 1 ;;
{% for h in range(n) %}
{% if in0_d3 <= 128 %}
    SET LR11 CR0 ; LD.MULT R0 LR2 {{cr.in0}} ;;
    DEC LR11 1 ;;
{% set start = h * in0_d3 %}
{% set end = (h + 1) * in0_d3 %}
{% for row in range(start // 128, (end + 127) // 128) %}
{% set count = [end, (row + 1) * 128]|min - [start, row * 128]|max %}
    SET LR6 CR0 ; SET LR9 CR0 ;;
{% if count > 1 %}    INC LR9 {{count - 1}} ;;
{% endif %}
{{name}}_vec_{{h}}_{{row}}:
    MULT.EE LR11 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR11 1 ; INC LR7 1 ; INC LR6 1 ; BLT.S LR6 LR9 {{name}}_vec_{{h}}_{{row}} ;;
{% if end >= (row + 1) * 128 %}
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
{% endif %}
{% endfor %}
    INC LR2 1 ;;
{% else %}
    SET LR11 CR0 ; SET LR6 CR0 ; LD.MULT R0 LR2 {{cr.in0}} ;;
{{name}}_pixel_{{h}}:
    MULT.EE LR11 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ;;
    BNE LR7 LR15 {{name}}_nostore_{{h}} ;;
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
{{name}}_nostore_{{h}}:
    INC LR6 1 ; BLT.S LR6 {{cr.width}} {{name}}_continue_{{h}} ;;
    B {{name}}_end_{{h}} ;;
{{name}}_continue_{{h}}:
    INC.MODP2 LR11 CR1 7 ;;
    BNE LR11 CR0 {{name}}_pixel_{{h}} ;;
    INC LR2 1 ; LD.MULT R0 LR2 {{cr.in0}} ; B {{name}}_pixel_{{h}} ;;
{{name}}_end_{{h}}:
    INC LR2 1 ;;
{% endif %}
{% endfor %}
{% if (n * in0_d3) % 128 %}
    ACTIVATE.QUANTIZE identity {{cr.tail}}.{{half}} {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endif %}
{% set zeros = ((9 * in0_d3 + 1279) // 1280) * 10 - ((n * in0_d3 + 127) // 128) %}
{% if zeros %}
    SET LR8 CR0 ;;
{{name}}_zero:
    ACTIVATE.QUANTIZE identity {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR8 1 ;;
    SET LR9 CR0 ;;
{% for j in range(0, zeros, 255) %}    INC LR9 {{[255, zeros - j]|min}} ;;
{% endfor %}
    BLT.S LR8 LR9 {{name}}_zero ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR15 CR0 ;;
    INC LR15 127 ;;
    SET LR10 CR0 ;;
plane:
    SET LR3 CR0 ;;
{% if in0_d2 > 9 %}
group_loop:
    {{ group(9, 'full', 'L') }}
    INC LR3 1 ;;
    BLT.S LR3 {{cr.groups}} group_loop ;;
{% endif %}
    {{ group(in0_d2 - ((in0_d2 - 1) // 9) * 9, 'last', 'H') }}
    INC LR10 1 ; BLT.S LR10 {{cr.planes}} plane ;;
    HALT ;;
