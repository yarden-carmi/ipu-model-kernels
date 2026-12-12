{# A group holds up to four spatial rows from one channel. Gather directly
   from the two channel bands of each packed input pair, without scratch. #}
{% set C = in0_d1 %}
{% set W = in0_d3 %}
{% set H = in0_d2 %}
{% set S = (W + 1) // 2 %}
{% set step = (2*C + 127) // 128 %}

{% macro elt(lane) %}
    MULT.EE {{lane}} CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1
{%- endmacro %}

{% macro addr(ptr, base, offset) %}
    ADD {{ptr}} {{base}} LR1 {% if offset %};; INC {{ptr}} {{offset}}{% endif %} ; LD.MULT R0 {{ptr}} {{cr.in0}} ;;
{% endmacro %}

{% macro span(y, x, n, tag) %}
{% set off = (y*S + x//2)*step %}
{% set odd = x % 2 %}
{% set pairs = (n-odd)//2 %}
{% if odd %}
    {{addr('LR13', 'LR14', off)}}
    {{elt('LR11')}} ;;
{% endif %}
{% if pairs %}
    {{addr('LR7', 'LR10', off + odd*step)}}
    ADD LR13 LR14 LR1 ; SET LR9 CR0 ;;
{% if off + odd*step %}
    INC LR13 {{off + odd*step}} ;;
{% endif %}
{% if pairs > 1 %}
    SET LR5 CR0 ;; INC LR5 {{pairs-1}} ;;
{% endif %}
pair_{{tag}}:
    {{elt('LR3')}} ; ADD LR7 LR7 {{cr.groupstride}} ; LD.MULT R0 LR13 {{cr.in0}} ;;
{% if pairs > 1 %}
    {{elt('LR11')}} ; ADD LR13 LR13 {{cr.groupstride}} ; INC LR9 1 ; LD.MULT R0 LR7 {{cr.in0}} ; BLT.S LR9 LR5 pair_{{tag}} ;;
{% else %}
    {{elt('LR11')}} {% if (n-odd)%2 %}; LD.MULT R0 LR7 {{cr.in0}}{% endif %} ;;
{% endif %}
{% endif %}
{% if (n-odd)%2 %}
{% if not pairs %}
    {{addr('LR7', 'LR10', off + odd*step)}}
{% endif %}
    {{elt('LR3')}} ;;
{% endif %}
{% endmacro %}

{% macro group(slots, tag, tail) %}
{% for row in range((4*W + 127)//128) %}
{% set lo = 128*row %}
{% set hi = [128*(row+1), slots*W]|min %}
{% if lo < hi %}
    SET LR8 CR0 ;; DEC LR8 1 ;;
{% if W % 2 == 0 %}
    {{span(lo//W, lo%W, hi-lo, tag ~ '_' ~ row)}}
{% else %}
{% for y in range(lo//W, (hi-1)//W+1) %}
{% set start = [lo, y*W]|max %}
{% set end = [hi, (y+1)*W]|min %}
    {{span(y, start-y*W, end-start, tag ~ '_' ~ row ~ '_' ~ y)}}
{% endfor %}
{% endif %}
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;
{% endif %}
    INC LR2 1 ; ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.full_ds if hi-lo == 128 or hi <= lo else tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
{% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    DEC LR2 1 ; SET LR10 CR0 ;;
batch:
    SET LR3 CR0 ; SET LR11 CR0 ; SET LR14 LR10 ;;
    INC LR11 {{C%128}} ; INC LR14 {{C//128}} ; SET LR15 CR0 ;;
channel:
    SET LR1 CR0 ; SET LR12 CR0 ;;
{% if H//4 %}
full_group:
    {{group(4, 'full', cr.full_tail)}}
    ADD LR1 LR1 {{cr.spatial_stride}} ; INC LR12 1 ; BLT.S LR12 {{cr.groups}} full_group ;;
{% endif %}
{% if H%4 %}
    {{group(H%4, 'partial', cr.partial_tail)}}
{% endif %}
    INC LR3 1 ; INC LR11 1 ;;
    BLT.S LR3 LR6 even_ok ;;
    SET LR3 CR0 ; INC LR10 1 ;;
even_ok:
    BLT.S LR11 LR6 odd_ok ;;
    SET LR11 CR0 ; INC LR14 1 ;;
odd_ok:
    INC LR15 1 ; BLT.S LR15 {{cr.channels}} channel ;;
{% if in0_d0 > 1 %}
    DEC LR10 {{C//128}} ;;
    ADD LR10 LR10 {{cr.batch_stride}} ; INC LR4 1 ; BLT.S LR4 {{cr.batch_limit}} batch ;;
{% endif %}
    HALT ;;
