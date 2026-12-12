{# Shape-preserving transpose. Each output lane comes from a different
   input row, so gather one scalar per word and pipeline the following load. #}
{% set w = in0_d3 %}
{% set tail = in0_d2 % 128 %}
{% macro gather(n, bound, ds, tag, end='') %}
    SUB LR8 LR0 CR1 ; ADD LR6 LR6 {{cr.pixel_stride}} ; LD.MULT R0 LR6 {{cr.in0}} ;;
{% if n > 1 %}
{{tag}}:
    MULT.EE LR5 CR1 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.ds_pair}}.H ; INC LR8 1 ; ADD LR6 LR6 {{cr.pixel_stride}} ; LD.MULT R0 LR6 {{cr.in0}} ; BLT.S LR8 {{bound}} {{tag}} ;;
{% endif %}
    MULT.EE LR5 CR1 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.ds_pair}}.H ; INC LR8 1 ; INC LR7 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR7 ; {{end}} ;;
{% endmacro %}
{% macro features(row, lane, n, tag) %}
    SET LR5 CR0 ; SET LR4 CR0 ; SET LR10 CR0 ;;
    INC LR10 {{n - 1}} ; INC LR5 {{lane}} ;;
{{tag}}_feature:
    SET LR6 LR3 ; SET LR9 CR0 ;;
{% if row %}
    INC LR6 {{row}} ;;
{% endif %}
    SUB LR6 LR6 {{cr.pixel_stride}} ;;
{% if in0_d2 >= 128 %}
{{tag}}_chunk:
    {{gather(128, cr.full_bound, cr.ds_pair ~ '.L', tag ~ '_gather', 'INC LR9 1 ; BLT.S LR9 ' ~ cr.full_chunks ~ ' ' ~ tag ~ '_chunk')}}
{% endif %}
{% if tail %}
    {{gather(tail, cr.tail_bound, cr.tail_ds ~ '.L', tag ~ '_tail')}}
{% endif %}
    INC LR5 1 ; INC LR4 1 ; BLT.S LR4 LR10 {{tag}}_feature ;;
{% endmacro %}
{% macro group(n, tag) %}
{% for c in range(n) %}
{% set start = c * w %}
{% set first = [w, 128 - start % 128] | min %}
    {{features(start // 128, start % 128, first, tag ~ '_' ~ c ~ '_a')}}
{% if first < w %}
    {{features(start // 128 + 1, 0, w - first, tag ~ '_' ~ c ~ '_b')}}
{% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR7 CR0 ;;
    DEC LR7 1 ;;
batch:
{% if in0_d1 >= 4 %}
    SET LR2 CR0 ;;
group:
    {{group(4, 'full')}}
    ADD LR3 LR3 {{cr.group_stride}} ; INC LR2 1 ; BLT.S LR2 {{cr.full_groups}} group ;;
{% endif %}
{% if in0_d1 % 4 %}
    {{group(in0_d1 % 4, 'partial')}}
    ADD LR3 LR3 {{cr.group_stride}} ;;
{% endif %}
    ADD LR3 LR3 {{cr.batch_skip}} ; INC LR1 1 ; BLT.S LR1 {{cr.last_batch}} batch ;;
    HALT ;;
