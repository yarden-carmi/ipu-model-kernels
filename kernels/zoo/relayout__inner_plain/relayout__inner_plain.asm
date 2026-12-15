{% macro number(r,n) %}
 SET {{r}} CR0 ;;
 {% if n <= 255 %}
 {% if n %}INC {{r}} {{n}} ;;{% endif %}
 {% else %}
 {% for bit in range(n.bit_length()-1,-1,-1) %}
 {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
 {% if (n // 2**bit) % 2 %}INC {{r}} 1 ;;{% endif %}
 {% endfor %}
 {% endif %}
{% endmacro %}
{% set C = (in0_d2 + 127) // 128 %}
{% macro segment(label, start, dest, count, source) %}
    SET LR5 LR3 ;;
    {% if start %}{{number('LR6', start * C)}} ADD LR5 LR5 LR6 ;;{% endif %}
    SUB LR5 LR5 {{cr.step}} ;;
    {{number('LR7', dest)}}
    DEC LR7 1 ;;
    LD.MULT R0 LR5 {{cr.in0}} ; ADD LR5 LR5 {{cr.step}} ;;
    {% if count > 1 %}
    {{number('LR9', count - 2)}}
{{label}}:
    MULT.EE {{source}} CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; LD.MULT R0 LR5 {{cr.in0}} ; ADD LR5 LR5 {{cr.step}} ; INC LR7 1 ; DEC LR9 1 ; BNE LR9 CR0 {{label}} ;;
    {% endif %}
    MULT.EE {{source}} CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ;;
{% endmacro %}
{% macro group(label, cols) %}
{% for row in range((2 * in0_d1 + 127) // 128) %}
    {% set lo = row * 128 %}
    {% set hi = [lo + 128, cols * in0_d1] | min %}
    {% if lo < hi %}
      {% set a = [hi, in0_d1] | min %}
      {% if lo < a %}{{segment(label ~ '_a' ~ row, lo, 0, a-lo, 'LR11')}}{% endif %}
      {% set b = [lo, in0_d1] | max %}
      {% if b < hi %}{{segment(label ~ '_b' ~ row, b-in0_d1, b-lo, hi-b, 'LR12')}}{% endif %}
      ACTIVATE.QUANTIZE identity {{cr.full if hi-lo == 128 else cr.tail if cols == 2 else cr.lasttail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
    {% else %}
      ACTIVATE.QUANTIZE identity {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
    {% endif %}
{% endfor %}
{% endmacro %}
    {{number('LR13', in0_d0 - 1)}}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR10 CR0 ;;
batch:
    SET LR3 LR2 ; SET LR11 CR0 ; SET LR8 CR0 ;;
{% if in0_d2 // 2 %}
group_loop:
    SET LR12 LR11 ;;
    INC LR12 1 ;;
    {{group('g', 2)}}
    INC LR11 2 ; INC LR8 1 ;;
    BNE LR11 {{cr.lanes}} no_carry ;;
    SET LR11 CR0 ; INC LR3 1 ;;
no_carry:
    BLT.S LR8 {{cr.groups}} group_loop ;;
{% endif %}
{% if in0_d2 % 2 %}
    {{group('last', 1)}}
{% endif %}
    ADD LR2 LR2 {{cr.batchstep}} ; INC LR10 1 ; BLT.S LR10 LR13 batch ;;
    HALT ;;
