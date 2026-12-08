{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.masks ~ '.L' %}
{% set ib = (s0_cin + 127) // 128 %}
{% set step = s0_w * ib %}
{% set paired = s0_kh == 3 and out0_d3 <= 16 %}
{% macro offset(r,n) %}
{% for i in range(0, n|abs, 255) %}
    {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255, n|abs-i]|min }} ;;
{% endfor %}
{% endmacro %}
{% macro dot() %}
{% for b in range(ib) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.weights }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR10 {{ full }} ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.weights }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR10 {{ full }} ; INC LR6 1 ; INC LR9 1 ;;
{% endfor %}
{% endmacro %}
{% macro tap_row(y) %}
{% if y < s0_padding %}    BLT.S LR7 CR0 skip_y{{y}} ;;{% endif %}
{% if y > s0_padding %}    BGE.S LR7 {{ cr.limits }}.L skip_y{{y}} ;;{% endif %}
    SET LR9 LR8 ;;
{% for x in range(s0_kw) %}
{% if s0_padding and x == 0 %}    BEQ LR3 CR0 skip_x{{y}}_{{x}} ;;{% endif %}
{% if s0_padding and x == 2 %}    BEQ LR3 {{ cr.xlimits }}.H skip_x{{y}}_{{x}} ;;{% endif %}
    {{ dot() }}
{% if s0_padding and x != 1 %}
    B done_x{{y}}_{{x}} ;;
skip_x{{y}}_{{x}}:
    INC LR6 {{2*ib}} ; INC LR9 {{ib}} ;;
done_x{{y}}_{{x}}:
{% endif %}
{% endfor %}
{% if y != s0_padding %}
    B done_y{{y}} ;;
skip_y{{y}}:
    INC LR6 {{2*ib*s0_kw}} ;;
done_y{{y}}:
{% endif %}
{% if not y == s0_kh-1 %}
    INC LR7 1 ;;
    {{ offset('LR8', step) }}
{% endif %}
{% endmacro %}

{% macro store(ds) %}
    LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
channel:
    SET LR2 CR0 ; SET LR4 CR0 ;;
    {{ offset('LR2', -s0_padding) }}
    {{ offset('LR4', -s0_padding*(step+ib)) }}
out_y:
    SET LR11 CR0 ; SET LR10 CR0 ;;
scanline:
    SET LR3 CR0 ;;
out_x:
    SET LR6 LR5 ; SET LR7 LR2 ; SET LR8 LR4 ; LD.MULT R0 LR5 {{ cr.weights }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR10 {{ cr.single }}.L ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.weights }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR10 {{ cr.single }}.L ; INC LR6 1 ;;
    {% for y in range(s0_kh) %}{{ tap_row(y) }}{% endfor %}
    INC LR4 {{ s0_stride*ib }} ; INC LR3 1 ; INC LR10 1 ; BLT.S LR3 {{ cr.xlimits }}.H out_x ;;
    {{ offset('LR4', s0_stride*(s0_w-out0_d3)*ib) }}
    INC LR2 {{s0_stride}} ;;
    {% if paired %}
    BNE LR11 CR0 store_pair ;;
    {% if out0_d2 % 2 %}BGE.S LR2 {{ cr.limits }}.H store_single ;;{% endif %}
    INC LR11 1 ; B scanline ;;
store_pair:
    {{ store(cr.single ~ '.H') }}
    {% if out0_d2 % 2 %}B stored ;;{% endif %}
    {% if out0_d2 % 2 %}
store_single:
    {{ store(cr.masks ~ '.H') }}
stored:
    {% endif %}
    {% else %}
    {{ store(cr.masks ~ '.H') }}
    {% endif %}
    INC LR1 1 ;;
    BLT.S LR2 {{ cr.limits }}.H out_y ;;
    INC LR5 {{2+2*s0_kh*s0_kw*ib}} ;;
    BLT.S LR5 {{ cr.wend }} channel ;;
    HALT ;;
