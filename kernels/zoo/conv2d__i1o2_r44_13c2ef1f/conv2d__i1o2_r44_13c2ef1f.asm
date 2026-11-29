{% set chunks = (cin + 127) // 128 %}
{% set step = stride * chunks %}
{% set rowstep = stride * in0_d3 * chunks %}
{% set total = 4 * out0_d2 %}
{% set tail = total % 128 %}
{% macro tap(y, x) %}
{% if x < padding %}
    SET LR10 LR4 ;;
    DEC LR10 {{padding-x}} ;;
    BLT.S LR10 CR0 skip_{{y}}_{{x}} ;;
{% elif x > padding %}
    SET LR10 LR4 ;;
    INC LR10 {{x-padding}} ;;
    BGE.S LR10 {{cr.width}} skip_{{y}}_{{x}} ;;
{% endif %}
    SET LR9 LR7 ;;
{% set off = ((y-padding)*in0_d3+(x-padding))*chunks %}
{% if off < 0 %}{% for j in range((-off + 30) // 31) %}    DEC LR9 {{[31, -off - j * 31]|min}} ;;{% endfor %}{% elif off > 0 %}{% for j in range((off + 126) // 127) %}    INC LR9 {{[127, off - j * 127]|min}} ;;{% endfor %}{% endif %}
{% for c in range(chunks) %}
    LD.MULT R0 LR9 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR8 {{cr.weights}} LR15 ;;
    MULT.RC.VV LR15 R0 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR6 {{cr.full}}.L ; INC LR9 1 ; INC LR8 1 ;;
{% endfor %}
{% if x != padding %}    B end_{{y}}_{{x}} ;;
skip_{{y}}_{{x}}:
    INC LR8 {{chunks}} ;;
end_{{y}}_{{x}}:
{% endif %}
{% endmacro %}
{% macro taprow(y) %}
{% if y < padding %}
    SET LR9 LR5 ;;
    DEC LR9 {{padding-y}} ;;
    BLT.S LR9 CR0 skip_row_{{y}} ;;
{% elif y > padding %}
    SET LR9 LR5 ;;
    INC LR9 {{y-padding}} ;;
    BGE.S LR9 {{cr.height}} skip_row_{{y}} ;;
{% endif %}
{% for x in range(kw) %}{{tap(y,x)}}{% endfor %}
{% if y != padding %}
    B end_row_{{y}} ;;
skip_row_{{y}}:
    INC LR8 {{kw * chunks}} ;;
end_row_{{y}}:
{% endif %}
{% endmacro %}
    SET LR15 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR13 CR0 ; SET LR3 CR0 ;;
    INC LR3 128 ;;
channel:
    SET LR4 CR0 ; SET LR11 CR0 ;;
group:
    SET LR14 CR0 ; SET LR5 CR0 ; SET LR7 LR11 ;;
row:
    SET LR6 CR0 ;;
pixel:
    LD.MULT R0 LR1 {{cr.weights}} ; SET LR8 LR1 ;;
    MULT.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR6 {{cr.one}}.L ; INC LR8 1 ;;
{% for y in range(kh) %}{{taprow(y)}}{% endfor %}
    INC LR6 1 ; INC LR14 1 ; INC LR5 {{stride}} ;;
{% for j in range((rowstep + 126) // 127) %}    INC LR7 {{[127, rowstep - j * 127]|min}} ;;{% endfor %}
    BLT.S LR5 {{cr.yend}} no_wrap ;;
    SET LR5 CR0 ; INC LR4 {{stride}} ; INC LR11 {{step}} ;;
    SET LR7 LR11 ;;
no_wrap:
    BGE.S LR14 {{cr.group_size}} store_last ;;
    BLT.S LR6 LR3 pixel ;;
    ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR0 ;;
    INC LR0 1 ; B row ;;
store_last:
    ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR0 ;;
    INC LR0 1 ;;
    BLT.S LR4 {{cr.xend}} group ;;
    INC LR13 1 ; INC LR1 {{1 + kh * kw * chunks}} ;;
    BLT.S LR13 {{cr.out0_d1}} channel ;;
    HALT ;;
