{# Each segment is contiguous both in a packed input row and an output row. #}
{% macro segment(tag, srcrow, src, dst, count) %}
    SET LR7 LR2 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    INC LR7 {{srcrow}} ; INC LR3 {{src}} ; INC LR4 {{dst}} ;;
    LD.MULT R0 LR7 {{cr.in0}} ; SET LR5 CR0 ; SET LR6 CR0 ;;
    INC LR6 {{count - 1}} ; DEC LR3 1 ; DEC LR4 1 ;;
seg_{{tag}}:
{% if count <= 32 %}
{% for i in range(count) %}
    MULT.EE LR3 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; INC LR3 1 ; INC LR4 1 ;;
{% endfor %}
{% else %}
    MULT.EE LR3 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; INC LR3 1 ; INC LR4 1 ; INC LR5 1 ; BLT.S LR5 LR6 seg_{{tag}} ;;
{% endif %}
{% endmacro %}
{% macro block(height, prefix) %}
{% set w = in0_d3 %}
{% set ir = (2*w + 127)//128 %}
{% set orows = (9*w + 127)//128 %}
{% for g in range((height + 8)//9) %}
{% set h = [9, height - 9*g]|min %}
{% for r in range(orows) %}
{% set lo = g*9*w + r*128 %}
{% set hi = [g*9*w + (r+1)*128, (g*9+h)*w]|min %}
{% for p in range((height+1)//2) %}
{% for k in range(ir) %}
{% set a = [lo, p*2*w + k*128]|max %}
{% set b = [hi, p*2*w + [2*w, (k+1)*128]|min]|min %}
{% if b > a %}
{{ segment(prefix ~ '_' ~ g ~ '_' ~ r ~ '_' ~ p ~ '_' ~ k, p*ir+k, a-p*2*w-k*128, a-lo, b-a) }}
{% endif %}
{% endfor %}
{% endfor %}
{% if hi <= lo %}
    ACTIVATE.QUANTIZE identity {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% elif hi-lo < 128 %}
    ACTIVATE.QUANTIZE identity {{cr.tail9 if h == 9 else cr.tailrem}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% else %}
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endif %}
{% endfor %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR9 CR0 ;;
channel:
{% if in0_d2 // 18 %}
    SET LR8 CR0 ;;
group:
{{ block(18, 'full') }}
    ADD LR2 LR2 {{cr.step}} ; INC LR8 1 ; BLT.S LR8 {{cr.groups}} group ;;
{% endif %}
{% if in0_d2 % 18 %}
{{ block(in0_d2 % 18, 'tail') }}
    ADD LR2 LR2 {{cr.tailstep}} ;;
{% endif %}
    INC LR9 1 ; BLT.S LR9 {{cr.channels}} channel ;;
    HALT ;;
