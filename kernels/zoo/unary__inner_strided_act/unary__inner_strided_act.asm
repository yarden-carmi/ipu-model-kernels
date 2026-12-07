{% set nc = (out0_d2 + 127) // 128 %}
# Exchange one bit of the channel row index with the low pixel lane bit
# per pass. The selected pixel bit replaces the channel bit in the row
# index, while the channel bit is appended at the top of the lane index.
{% macro mult(reg, first=false, last=false) -%}
MULT.VE LR{{ reg }} {{ cr.up if first else cr.down if last else 'CR1' }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 ~ '.L' if first else cr.up ~ '.H' }}
{%- endmacro %}

{% macro scratch_block(tag, step, groups, src, dest, qf) %}
# Eight pairs per trip. Keep both rows live through the even/odd
# exchange, then refill R0 alongside the odd store for the next pair.
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR7 CR0 ;;
    DEC LR3 1 ; INC LR7 {{groups*step//8-1}} ;;
block_{{tag}}:
    INC LR3 {{step}} ; LD.MULT R0 LR2 {{src}} ;;
{% for pair in range(8) %}
{% set advance = step+1 if (pair+1) % step == 0 else 1 %}
{% set prev_advance = step+1 if pair and pair % step == 0 else 1 %}
    {{ mult(0) }} ; ACC.STRIDE 16 on off LR0 ; INC LR3 {{prev_advance}} ; LD.MULT R1 LR3 {{src}} ;;
    {{ mult(1) }} ; ACC.STRIDE 16 on off LR8 ; ACTIVATE.QUANTIZE identity {{cr.active}}.L {{qf}} {{dest}} LR2 ;;
    {{ mult(0) }} ; ACC.STRIDE 16 on_inv off LR0 ; INC LR2 {{advance}} ;;
    {{ mult(1) }} ; ACC.STRIDE 16 on_inv off LR8 ; ACTIVATE.QUANTIZE identity {{cr.active}}.L {{qf}} {{dest}} LR3 {% if pair < 7 %}; LD.MULT R0 LR2 {{src}}{% else %}; DEC LR7 1 ; BLT.S LR0 LR7 block_{{tag}}{% endif %} ;;
{% endfor %}
{% endmacro %}

{% macro transpose(tag, width, ds) %}
    SET LR6 CR0 ; SET LR2 LR12 ; ADD LR3 LR12 {{ cr.in_step }}.L ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    SET LR5 CR1 ; SET LR4 CR0 ; INC LR6 {{width//2-1}} ;;
first_{{tag}}:
    {{ mult(0, first=true) }} ; ACC.STRIDE 16 on off LR0 ; LD.MULT R1 LR3 {{ cr.in0 }} ;;
    {{ mult(1, first=true) }} ; ACC.STRIDE 16 on off LR8 ; ACTIVATE.QUANTIZE relu {{ cr.active }}.L {{ cr.up }}.H {{ cr.even }} LR4 ;;
    {{ mult(0, first=true) }} ; ACC.STRIDE 16 on_inv off LR0 ; ADD LR2 LR2 {{ cr.in_step }}.H ; INC LR4 2 ;;
    {{ mult(1, first=true) }} ; ACC.STRIDE 16 on_inv off LR8 ; ACTIVATE.QUANTIZE relu {{ cr.active }}.L {{ cr.up }}.H {{ cr.even }} LR5 ; ADD LR3 LR3 {{ cr.in_step }}.H ; DEC LR6 1 ; BGE.S LR0 LR6 first_end_{{tag}} ;;
    INC LR5 2 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BEQ LR0 CR0 first_{{tag}} ;;
first_end_{{tag}}:
{% for bit in range(1,7) %}
{% set step = 2**bit %}
{% set last = bit == 6 %}
{% set src = cr.even if bit % 2 else cr.odd %}
{% set dest = cr.out0 if last else cr.odd if bit % 2 else cr.even %}
{% set qf = cr.qf_out0 ~ '.L' if last else cr.up ~ '.H' %}
{% set act = act_out0 if last else 'identity' %}
{% set full_groups = width // (2*step) %}
{% if bit <= 3 %}
    {{ scratch_block(tag ~ '_' ~ bit, step, full_groups, src, dest, qf) }}
{% elif full_groups %}
    SET LR2 CR0 ; SET LR7 CR0 {% if last %}; SET LR4 LR13{% endif %} ;;
    INC LR7 {{full_groups-1}} {% if last %}; SET LR5 LR13{% endif %} ;;
{% if last %}
    INC LR5 {{63*nc}} ;;
{% endif %}
groups_{{tag}}_{{bit}}:
    SET LR3 LR2 ; SET LR6 CR0 ;;
    INC LR3 {{step-1}} ; INC LR6 {{step-1}} ; LD.MULT R0 LR2 {{src}} ;;
pair_{{tag}}_{{bit}}:
    {{ mult(0,last=last) }} ; ACC.STRIDE 16 on off LR0 ; INC LR3 1 {% if last %}; INC LR5 {{nc}}{% endif %} ; LD.MULT R1 LR3 {{src}} ;;
    {{ mult(1,last=last) }} ; ACC.STRIDE 16 on off LR8 ; ACTIVATE.QUANTIZE {{act}} {{ds if last else cr.active ~ '.L'}} {{qf}} {{dest}} LR{{4 if last else 2}} ;;
    {{ mult(0,last=last) }} ; ACC.STRIDE 16 on_inv off LR0 ; INC LR2 1 {% if last %}; INC LR4 {{nc}}{% endif %} ;;
    {{ mult(1,last=last) }} ; ACC.STRIDE 16 on_inv off LR8 ; ACTIVATE.QUANTIZE {{act}} {{ds if last else cr.active ~ '.L'}} {{qf}} {{dest}} LR{{5 if last else 3}} ; DEC LR6 1 ; LD.MULT R0 LR2 {{src}} ; BLT.S LR0 LR6 pair_{{tag}}_{{bit}} ;;
{% if full_groups > 1 %}
    INC LR2 {{step}} ; DEC LR7 1 ; BLT.S LR0 LR7 groups_{{tag}}_{{bit}} ;;
{% endif %}
{% endif %}
{% if width % (2*step) or (not full_groups) %}
# A missing channel half contributes no lanes to the final store. Keep
# only the populated half in scratch so unused accumulator lanes stay out.
{% set start = full_groups * 2*step %}
{% set count = [width-start,step]|min if start else step %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR6 CR0 ;;
    INC LR2 {{start}} ; INC LR3 {{start+step}} ; INC LR6 {{count-1}} ;;
{% if last %}
    SET LR4 LR13 ; SET LR5 LR13 ;;
    INC LR5 {{63*nc}} ;;
    INC LR5 {{nc}} ;;
{% endif %}
single_{{tag}}_{{bit}}:
    LD.MULT R0 LR2 {{src}} ;;
    {{ mult(0,last=last) }} ; ACC.STRIDE 16 on off LR0 ; ACTIVATE.QUANTIZE {{act}} {{ds if last else cr.half ~ '.L'}} {{qf}} {{dest}} LR{{4 if last else 2}} ;;
    {{ mult(0,last=last) }} ; ACC.STRIDE 16 on_inv off LR0 ; ACTIVATE.QUANTIZE {{act}} {{ds if last else cr.half ~ '.L'}} {{qf}} {{dest}} LR{{5 if last else 3}} ;;
{% if last %}
    INC LR4 {{nc}} ; INC LR5 {{nc}} ;;
{% endif %}
    INC LR2 1 ; INC LR3 1 ; DEC LR6 1 ; BLT.S LR0 LR6 single_{{tag}}_{{bit}} ;;
{% endif %}
{% endfor %}
{% endmacro %}

    INC LR1 128 ; INC LR8 2 ; SUB LR9 LR9 {{ cr.tile_dims }}.H ;;
tile:
    SET LR12 LR10 ; SET LR13 LR11 ; SET LR15 CR0 ;;
{% if nc > 1 %}
    INC LR15 {{nc-2}} ;;
full:
    {{ transpose('full',128,cr.active ~ '.L') }}
    ADD LR12 LR12 {{ cr.tile_step }} ; DEC LR15 1 ; INC LR13 1 ; BLT.S LR0 LR15 full ;;
{% endif %}
    {{ transpose('tail',(out0_d2-1)%128+1,cr.active ~ '.H') }}
    ADD LR11 LR11 {{ cr.tile_dims }}.H ; INC LR10 1 ; INC LR14 1 ; BGE.S LR11 LR9 done ;;
    BLT.S LR14 {{ cr.tile_dims }}.L tile ;;
    SET LR14 CR0 ; ADD LR10 LR10 {{ cr.batch_skip }} ; BEQ LR0 CR0 tile ;;
done:
    HALT ;;
