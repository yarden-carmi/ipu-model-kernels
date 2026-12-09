{% set nc = (out0_d2 + 127) // 128 %}
{% if false %}
{% set pack = 128 // out0_d2 %}
{% if out0_d2 == 32 %}
    SET LR0 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR14 CR0 ; SET LR15 CR0 ; DEC LR13 1 ;;
    SET LR9 {{ cr.up }} ; SET LR11 {{ cr.down }} ;;
batch32:
    SET LR14 CR0 ;;
block32:
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR10 CR0 ;;
    SET LR9 {{ cr.up }} ; SET LR11 {{ cr.down }} ; DEC LR7 {{pack}} ;;
    ADD LR5 LR12 LR14 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
pixel32:
{% for channel in range(32) %}
{% if channel == 0 %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 {{ 8-pack }} ; ADD LR5 LR5 {{ cr.in_step }}.L ; INC LR7 {{pack}} ; INC LR13 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% elif channel == 31 %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 {{ 8-pack }} ; ADD LR5 LR12 LR14 ; ADDBI LRD10 1 ;;
{% else %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 {{ 8-pack }} ; ADD LR5 LR5 {{ cr.in_step }}.L ; ADDBI LRD10 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; ADDBI LRD8 {{pack}} ; SET LR10 CR0 ; SET LR11 {{ cr.down }} ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR7 {{ cr.batch_skip }} pixel32 ;;
    INC LR14 1 ; BLT.S LR14 {{ cr.tile_step }} block32 ;;
    ADD LR12 LR12 {{ cr.batch_skip }} ; INC LR15 1 ;;
    INC LR12 {{pack}} ; BLT.S LR15 {{ cr.tile_dims }} batch32 ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR14 CR0 ; SET LR15 CR0 ; DEC LR13 1 ;;
batch_packed:
    SET LR14 CR0 ;;
block_packed:
    SET LR7 CR0 ;;
pixel_packed:
    SET LR5 LR12 ; SET LR6 CR0 ;;
    ADD LR5 LR5 LR14 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR9 {{ cr.up }} ; SET LR11 {{ cr.down }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    ADDB LRD8 LR7 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 {{ 8-pack }} ; ADD LR5 LR5 {{ cr.in_step }}.L ; INC LR6 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
channel_packed:
{% if out0_d2 == 32 %}
{% for channel in range(31) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 {{ 8-pack }} ; ADD LR5 LR5 {{ cr.in_step }}.L ; ADDBI LRD10 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% endfor %}
{% else %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 {{ 8-pack }} ; ADD LR5 LR5 {{ cr.in_step }}.L ; INC LR6 1 ; ADDBI LRD10 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR6 {{ cr.half }} channel_packed ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; INC LR7 {{pack}} ; BLT.S LR7 {{ cr.batch_skip }} pixel_packed ;;
    INC LR14 1 ; BLT.S LR14 {{ cr.tile_step }} block_packed ;;
    SUB LR12 LR5 LR14 ; INC LR15 1 ;;
    INC LR12 1 ; BLT.S LR15 {{ cr.tile_dims }} batch_packed ;;
    HALT ;;
{% endif %}
{% else %}
# Exchange one bit of the channel row index with the low pixel lane bit
# per pass. The selected pixel bit replaces the channel bit in the row
# index, while the channel bit is appended at the top of the lane index.
{% macro mult(reg, first=false, last=false) -%}
MULT.VE LR{{ reg }} {{ cr.up if first else cr.down if last else 'CR1' }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 ~ '.L' if first else cr.up ~ '.H' }}
{%- endmacro %}

{% macro scratch_block(tag, step, groups, src, dest, qf) %}
{% set pairs = 16 %}
# Sixteen pairs per trip. Refill R0 alongside the odd store, including
# across the loop backedge. Wrap the final prefetch inside scratch.
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR7 CR0 ; LD.MULT R0 LR2 {{src}} ;;
    DEC LR3 1 ; INC LR7 {{groups*step//pairs-1}} ; SET LR5 CR0 ;;
block_{{tag}}:
{% set unroll = 2 if step == 2 and groups*step//pairs == 4 else 1 %}
{% for trip in range(unroll) %}
{% for pair in range(pairs) %}
{% set advance = step+1 if (pair+1) % step == 0 else 1 %}
{% set prev_advance = step+1 if pair % step == 0 else 1 %}
    {{ mult(0) }} ; ACC.STRIDE 16 on off LR0 ; INC LR3 {{prev_advance}} {% if pair == 0 %}; INC LR5 {{step+1}}{% endif %} ; LD.MULT R1 LR3 {{src}} ;;
    {{ mult(1) }} ; ACC.STRIDE 16 on off LR8 ; ACTIVATE.QUANTIZE identity {{cr.active}}.L {{qf}} {{dest}} LR2 ;;
    {{ mult(0) }} ; ACC.STRIDE 16 on_inv off LR0 {% if pair < pairs-1 %}; INC LR2 {{advance}}{% else %}; INC.MODP2 LR2 LR5 7{% endif %} ;;
    {{ mult(1) }} ; ACC.STRIDE 16 on_inv off LR8 ; ACTIVATE.QUANTIZE identity {{cr.active}}.L {{qf}} {{dest}} LR3 ; LD.MULT R0 LR2 {{src}} {% if pair == pairs-1 %}; DEC LR7 1 ; SET LR5 CR0 {% if trip == unroll-1 %}; BLT.S LR0 LR7 block_{{tag}}{% endif %}{% endif %} ;;
{% endfor %}
{% endfor %}
{% endmacro %}

{% macro first_pair(refill, control='') %}
    {{ mult(0, first=true) }} ; ACC.STRIDE 16 on off LR0 ; LD.MULT R1 LR3 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.in_step }}.H ; INC LR5 2 ;;
    {{ mult(1, first=true) }} ; ACC.STRIDE 16 on off LR8 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.up }}.H {{ cr.even }} LR4 ; ADD LR3 LR3 {{ cr.in_step }}.H ;;
    {{ mult(0, first=true) }} ; ACC.STRIDE 16 on_inv off LR0 ; INC LR4 2 {% if refill %}; LD.MULT R0 LR2 {{ cr.in0 }}{% endif %} ;;
    {{ mult(1, first=true) }} ; ACC.STRIDE 16 on_inv off LR8 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.up }}.H {{ cr.even }} LR5 {{ control }} ;;
{% endmacro %}

{% macro transpose(tag, width, ds) %}
    SET LR2 LR12 ; ADD LR3 LR12 {{ cr.in_step }}.L ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    SET LR5 CR1 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    DEC LR5 2 ; INC LR6 {{width//2-2}} ;;
first_{{tag}}:
    {{ first_pair(true, '; DEC LR6 1 ; BLT.S LR0 LR6 first_' ~ tag) }}
    {{ first_pair(false) }}
{% for bit in range(1,7) %}
{% set step = 2**bit %}
{% set last = bit == 6 %}
{% set src = cr.even if bit % 2 else cr.odd %}
{% set dest = cr.out0 if last else cr.odd if bit % 2 else cr.even %}
{% set qf = cr.qf_out0 ~ '.L' if last else cr.up ~ '.H' %}
{% set act = act_out0 if last else 'identity' %}
{% set full_groups = width // (2*step) %}
{% if bit <= 4 and full_groups and full_groups * step >= 16 %}
    {{ scratch_block(tag ~ '_' ~ bit, step, full_groups, src, dest, qf) }}
{% elif full_groups %}
    SET LR2 CR0 {% if last %}; SET LR4 LR13{% endif %} ;;
    {% if last %}SET LR5 LR13 ;;{% endif %}
{% if last %}
    INC LR5 {{63*nc}} ;;
{% endif %}
{% for group in range(full_groups) %}
    SET LR3 LR2 ; SET LR6 CR0 ;;
    INC LR3 {{step-1}} ; INC LR6 {{step-1}} ; LD.MULT R0 LR2 {{src}} ;;
pair_{{tag}}_{{bit}}_{{group}}:
    {{ mult(0,last=last) }} ; ACC.STRIDE 16 on off LR0 ; INC LR3 1 {% if last %}; INC LR5 {{nc}}{% endif %} ; LD.MULT R1 LR3 {{src}} ;;
    {{ mult(1,last=last) }} ; ACC.STRIDE 16 on off LR8 ; ACTIVATE.QUANTIZE {{act}} {{ds if last else cr.active ~ '.L'}} {{qf}} {{dest}} LR{{4 if last else 2}} ;;
    {{ mult(0,last=last) }} ; ACC.STRIDE 16 on_inv off LR0 ; INC LR2 1 {% if last %}; INC LR4 {{nc}}{% endif %} ;;
    {{ mult(1,last=last) }} ; ACC.STRIDE 16 on_inv off LR8 ; ACTIVATE.QUANTIZE {{act}} {{ds if last else cr.active ~ '.L'}} {{qf}} {{dest}} LR{{5 if last else 3}} ; DEC LR6 1 ; LD.MULT R0 LR2 {{src}} ; BLT.S LR0 LR6 pair_{{tag}}_{{bit}}_{{group}} ;;
{% if group + 1 < full_groups %}
    INC LR2 {{step}} ;;
{% endif %}
{% endfor %}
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
{% endif %}
