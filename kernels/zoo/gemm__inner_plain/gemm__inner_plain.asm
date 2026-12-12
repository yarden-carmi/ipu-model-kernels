{% set kc = (k + 127) // 128 %}
{% set resident = kc <= 4 %}
{% set slots = ['LR0', 'LR10', 'LR11', 'LR12'] %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.body ~ '.L' %}
{% set kd = cr.ktail ~ '.L' %}
{% set bd = cr.one ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{# Keep the original per-channel K chunks, but reduce a K-lane product
   directly into its output slot rather than broadcasting over M. #}
{% macro weight() %}LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1{% endmacro %}
{% macro multiply(slot, mask, first=false) %}
MULT.RC.VV {{slot}} R0 0 LR0 {{mask}} {{iq}} ; AGG.SUM{% if first %}.FIRST{% endif %} LR3 {{mask}}
{%- endmacro %}
{% macro store(mask) %}
    ACTIVATE.QUANTIZE {{act}} {{mask}} {{oq}} {{cr.out0}} LR5 ; INC LR5 1 ; SET LR3 CR0 ; DEC LR7 1 ;;
{%- endmacro %}
{% set packed = 2 if out0_d3 <= 64 and out0_d2 % 2 == 0 else 1 %}
{% set run = out0_d3 * packed %}
{% if resident and not bias and kc == (in0_d2 + 127) // 128 and run <= 128 and run % 8 == 0 and n % run == 0 %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR5 CR0 ;;
    DEC LR8 1 ; DEC LR5 1 ;;
    SET LR14 CR0 ;; INC LR14 {{run}} ;;
{% for i in range(1, kc) %}
{% if i == 1 %}
    SET {{slots[i]}} CR0 ;; INC {{slots[i]}} 128 ;;
{% else %}
    ADD {{slots[i]}} {{slots[i - 1]}} LR10 ;;
{% endif %}
{% endfor %}
fast_sample:
    SET LR2 CR0 ; SET LR4 {{cr.n}} ;;
{% for slot in slots[:kc] %}
    LD.MULT.CYCLIC LR8 {{cr.in0}} {{slot}} ; INC LR8 1 ;;
{% endfor %}
    {{weight()}} ;;
fast_row:
    SET LR3 CR0 ; SET LR7 CR0 ;;
    DEC LR3 1 ; INC LR7 {{run // 8}} ;;
fast_group:
{% for i in range(8) %}
{% for slot in slots[:kc] %}
    {{multiply(slot, kd if loop.last else ds, loop.first)}} ; LD.MULT R0 LR2 {{cr.w}} ; INC LR2 {{2 if loop.last else 1}}{% if loop.first %} ; INC LR3 1{% endif %}{% if loop.last and i == 7 %} ; DEC LR7 1 ; BNE LR7 CR1 fast_group{% endif %} ;;
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE {{act}} {{cr.tail}}.L {{oq}} {{cr.out0}} LR5 ; INC LR5 1 ; DEC LR4 {{run}} ; BNE LR4 LR14 fast_row ;;
    BNE LR5 {{cr.out_last}} fast_sample ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR3 CR0 ; SET LR7 {{cr.width}} ; SET LR6 {{cr.tail_last}} ;;
    DEC LR5 1 ;;
{% if resident and kc > 1 %}
    SET LR10 CR0 ;; INC LR10 128 ;;
{% if kc > 2 %}
    ADD LR11 LR10 LR10 ;;
{% if kc > 3 %}
    ADD LR12 LR11 LR10 ;;
{% endif %}
{% endif %}
{% endif %}
{% if out0_d3 > 128 %}
    SET LR13 CR0 ;; INC LR13 127 ;;
    SET LR6 LR13 ;;
{% endif %}
sample:
    SET LR2 CR0 ; SET LR4 {{cr.n}} ; SET LR8 LR1 ;;
{% if bias %}
    DEC LR2 1 ;;
{% endif %}
{% if resident %}
    DEC LR8 1 ;;
{% for slot in slots[:kc] %}
    LD.MULT.CYCLIC LR8 {{cr.in0}} {{slot}} ; INC LR8 1 ;;
{% endfor %}
{% endif %}
dot:
{% if not resident %}
    SET LR8 LR1 ;; DEC LR8 1 ;;
    SET LR9 CR0 ;; INC LR9 {{kc}} ;;
{% endif %}
    {{weight()}} ;;
{% if bias %}
    MULT.VE LR0 CR1 0 LR0 {{bd}} {{iq}} ; AGG.SUM.FIRST LR3 {{bd}} ; {{weight()}} ;;
{% endif %}
{% if resident %}
{% for slot in slots[:kc] %}
    {{multiply(slot, kd if loop.last else ds, loop.first and not bias)}}{% if not loop.last %} ; {{weight()}}{% endif %} ;;
{% endfor %}
{% else %}
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ; INC LR8 1 ; DEC LR9 1 ;;
    {{multiply('LR0', ds, not bias)}} ; {{weight()}} ;;
long_dot:
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ; INC LR8 1 ; DEC LR9 1 ; BEQ LR9 CR1 long_last ;;
    {{multiply('LR0', ds)}} ; {{weight()}} ; B long_dot ;;
long_last:
    {{multiply('LR0', kd)}} ;;
{% endif %}
    INC LR3 1 ; DEC LR4 1{% if not bias %} ; INC LR2 1{% endif %} ; BEQ LR3 LR6 write_row ;;
next_dot:
    BNE LR4 CR0 dot ;;
    ADD LR1 LR1 {{cr.chunks}} ; B sample ;;
write_row:
{% if out0_d3 > 128 and out0_d3 % 128 %}
    BEQ LR7 CR1 write_tail ;;
    {{store(ds)}}
    BNE LR7 CR1 next_dot ;;
    SET LR6 {{cr.tail_last}} ; B next_dot ;;
write_tail:
{% endif %}
    {{store(cr.tail ~ '.L')}}
    BEQ LR5 {{cr.out_last}} done ;;
    BNE LR7 CR0 next_dot ;;
    SET LR7 {{cr.width}}{% if out0_d3 > 128 %} ; SET LR6 LR13{% endif %} ; B next_dot ;;
done:
    HALT ;;
{% endif %}
