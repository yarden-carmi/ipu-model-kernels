{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set nq = cr.qf_norm ~ '.L' %}
{% set full = 'CR15.L' %}
{% set tail = cr.desc ~ '.L' %}
{% set single = cr.desc ~ '.H' %}
{% set groups = (s0_n + 127) // 128 %}
{% macro imm(r,n) %}
    SET {{r}} CR0 ;;
{% for b in range(n.bit_length()-1,-1,-1) %}
    {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
    {% if (n // 2**b) % 2 %}INC {{r}} 1 ;;{% endif %}
{% endfor %}
{% endmacro %}
{% macro lut(base) %}
    SET LR1 CR0 ;; DEC LR1 1 ;;
{% for j in range(5) %}
    LD.LUT {{j}} {{base}} LR1 ; INC LR1 1 ;;
{% endfor %}
{% endmacro %}
{% macro vec(op,q=nq,ds=full) %}MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.{{op}}{% endmacro %}
{% macro ld(p,b=cr.tmp) %}LD.MULT R0 {{p}} {{b}}{% endmacro %}
{% macro cy(p,slot='LR0',b=cr.tmp) %}LD.MULT.CYCLIC {{p}} {{b}} {{slot}}{% endmacro %}
{% macro store(p,act='identity',ds=full,q=nq,b=cr.tmp) %}ACTIVATE.QUANTIZE {{act}} {{ds}} {{q}} {{b}} {{p}}{% endmacro %}
{% macro taps(label,count) %}
    {{imm('LR7',count-1)}}
    SET LR8 CR0 ;; DEC LR8 1 ;;
{{label}}:
{% for digit in range(2) %}
    MULT.RC.VE LR0 LR8 0 LR0 {{full}} {{iq}} ; ACC.ADD ; {{cy('LR4','LR0',cr.w)}} ; INC LR4 1{% if loop.first %} ; INC LR8 1{% endif %}{% if loop.last %} ; BLT.S LR8 LR7 {{label}}{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR14 CR0 ; SET LR15 CR0 ;; INC LR15 128 ;;
row:
    {{lut(cr.lut)}}
    {{imm('LR11',4*groups+4)}}
    SET LR4 CR0 ; SET LR3 CR0 ; SET LR9 CR0 ;; INC LR9 32 ;;
gemm_group:
    {{ld('LR4',cr.w)}} ; SET LR5 LR12 ;;
    {{vec('ADD.FIRST',iq)}} ; {{ld('LR4',cr.w)}} ; INC LR4 1 ;;
    {{vec('ADD',iq)}} ; {{cy('LR4','LR0',cr.w)}} ; INC LR4 1 ;;
{% if s0_k // 128 %}
    {{imm('LR6',s0_k // 128)}}
k_chunk:
    {{ld('LR5',cr.in0)}} ;; INC LR5 1 ;;
    {{taps('k_tap',128)}}
    DEC LR6 1 ;; BNE LR6 CR0 k_chunk ;;
{% endif %}
{% if s0_k % 128 %}
    {{ld('LR5',cr.in0)}} ;; INC LR5 1 ;;
    {{taps('k_tail',s0_k % 128)}}
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.MAX ; INC LR3 1 ;;
{% macro gelu(ds,label) %}
    {{ld('LR11',cr.norm)}} ; SET LR2 CR1 ; SET LR10 CR0 ;;
    MULT.EE LR2 CR1 0 LR0 {{ds}} {{nq}} ; ACC.ADD ; {{store('LR10','generic',ds)}} ;;
    INC LR2 1 ; SET LR7 CR0 ;; INC LR7 30 ;;
sample_{{label}}:
    MULT.EE LR2 CR1 0 LR0 {{ds}} {{nq}} ; ACC.ADD ; {{store('LR10','generic',ds)}} ; INC LR10 1 ; BLT.S LR10 LR7 sample_{{label}} ;;
    {{cy('LR0')}} ; SET LR10 CR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{nq}} ; ACC.ADD.FIRST ; {{cy('LR10')}} ; INC LR10 1 ;;
sum_{{label}}:
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{nq}} ; ACC.ADD ; {{cy('LR10')}} ; INC LR10 1 ; BLT.S LR10 LR7 sum_{{label}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{nq}} ; ACC.ADD ; {{store('LR9',ds=ds,q=oq)}} ;;
{% endmacro %}
{% if s0_n % 128 and groups > 1 %}BEQ LR3 {{cr.chunks}} gelu_tail ;;{% endif %}
{% if groups > 1 or not s0_n % 128 %}
    {{gelu(full,'full')}}
    INC LR9 1 ; INC LR4 1 ; BLT.S LR3 {{cr.chunks}} gemm_group ;;
{% endif %}
{% if s0_n % 128 %}
gelu_tail:
    {{gelu(tail,'tail')}}
{% endif %}

    {# Mean is kept as two NX8 digits. #}
    {{cy('LR0','LR15',cr.norm)}} ; SET LR3 {{cr.chunks}} ; SET LR9 CR0 ;; INC LR9 32 ;;
    {{ld('LR9')}} ;;
    INC LR9 1 ; DEC LR3 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{oq}} ; AGG.SUM.FIRST LR0 {{full}} ; BEQ LR3 CR0 sum_done ;;
sum_more:
    {{ld('LR9')}} ;;
    INC LR9 1 ; DEC LR3 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{oq}} ; AGG.SUM LR0 {{full}} ; BNE LR3 CR0 sum_more ;;
sum_done:
{% macro split2(p,ds) %}
    {{store(p,ds=ds)}} ;;
    {{ld(p)}} ;;
    {{vec('SUB',nq,ds)}} ; {{store(p,ds=ds)}} ; INC {{p}} 1 ;;
    INC {{p}} 1 ;;
{% endmacro %}
    SET LR2 CR0 ;; INC LR2 2 ;;
    {{split2('LR2',single)}}
    SET LR2 CR0 ;; INC LR2 2 ;;
    {{ld('LR2')}} ;;
    MULT.RC.VV LR15 R0 0 LR0 {{single}} {{nq}} ; ACC.ADD.FIRST ; {{ld('LR2')}} ; INC LR2 1 ;;
    MULT.RC.VV LR15 R0 0 LR0 {{single}} {{nq}} ; ACC.ADD ;;
    SET LR2 CR0 ;;
    {{split2('LR2',single)}}

    SET LR9 CR0 ; SET LR3 {{cr.chunks}} ;; INC LR9 32 ;;
    ADD LR7 LR9 {{cr.chunks}} ;;
{% macro center(ds) %}
    {{ld('LR9')}} ;;
    {{vec('ADD.FIRST',oq,ds)}} ; {{ld('LR0')}} ; SET LR1 CR1 ; INC LR9 1 ;;
    MULT.EE LR0 CR1 0 LR0 {{ds}} {{nq}} ; ACC.SUB ; {{ld('LR1')}} ;;
    MULT.EE LR0 CR1 0 LR0 {{ds}} {{nq}} ; ACC.SUB ;;
    {{split2('LR7',ds)}}
{% endmacro %}
{% if s0_n % 128 %}DEC LR3 1 ;; BEQ LR3 CR0 center_tail ;;{% endif %}
{% if groups > 1 or not s0_n % 128 %}
center_loop:
    {{center(full)}}
    DEC LR3 1 ;; BNE LR3 CR0 center_loop ;;
{% endif %}
{% if s0_n % 128 %}
center_tail:
    {{center(tail)}}
{% endif %}
    SET LR9 CR0 ; SET LR3 {{cr.chunks}} ;; INC LR9 32 ;;
    ADD LR9 LR9 {{cr.chunks}} ;;
{% macro squares(op) %}
    {{cy('LR9')}} ;;
    MULT.RC.VS LR0 0 LR0 {{full}} {{nq}} ; AGG.SUM{{op}} LR0 {{full}} ; {{ld('LR9')}} ; INC LR9 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{nq}} ; AGG.SUM LR0 {{full}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{nq}} ; AGG.SUM LR0 {{full}} ; {{cy('LR9')}} ;;
    MULT.RC.VS LR0 0 LR0 {{full}} {{nq}} ; AGG.SUM LR0 {{full}} ; INC LR9 1 ;;
{% endmacro %}
    {{squares('.FIRST')}}
    DEC LR3 1 ;; BEQ LR3 CR0 variance_ready ;;
square_loop:
    {{squares('')}}
    DEC LR3 1 ;; BNE LR3 CR0 square_loop ;;
variance_ready:
    {{lut(cr.lut_rsqrt)}}
    SET LR1 CR1 ; SET LR2 CR0 ;; INC LR2 2 ;;
    {{ld('LR1',cr.norm)}} ;;
    {{vec('ADD',nq,single)}} ; {{store('LR2','rsqrt',single)}} ;;

    SET LR9 CR0 ; SET LR4 CR0 ; SET LR3 {{cr.chunks}} ;;
    INC LR9 32 ; INC LR4 4 ;; ADD LR9 LR9 {{cr.chunks}} ;;
{% macro affine(ds) %}
    {{cy('LR9')}} ;;
    {{cy('LR9','LR15')}} ; INC LR9 1 ;;
    INC LR9 1 ;;
{% for digit in range(2) %}
    {{ld('LR4',cr.norm)}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{nq}} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ; INC LR4 1 ;;
    MULT.RC.VV LR15 R0 0 LR0 {{ds}} {{nq}} ; ACC.ADD ;;
{% endfor %}
    {{store('LR0',ds=ds)}} ; SET LR1 CR1 ;;
    {{ld('LR0')}} ;;
    {{vec('SUB',nq,ds)}} ; {{store('LR1',ds=ds)}} ;;
    SET LR2 CR0 ;; INC LR2 2 ;;
    {{cy('LR0')}} ;;
    {{ld('LR2')}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{nq}} ; ACC.ADD.FIRST ; {{cy('LR1')}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{nq}} ; ACC.ADD ;;
{% for digit in range(2) %}
    {{ld('LR4',cr.norm)}} ;;
    {{vec('ADD',nq,ds)}} ; INC LR4 1{% if loop.last %} ; {{store('LR14',act_out0|default('identity'),ds,oq,cr.out0)}}{% endif %} ;;
{% endfor %}
    INC LR14 1 ;;
{% endmacro %}
{% if s0_n % 128 %}DEC LR3 1 ;; BEQ LR3 CR0 affine_tail ;;{% endif %}
{% if groups > 1 or not s0_n % 128 %}
affine_loop:
    {{affine(full)}}
    DEC LR3 1 ;; BNE LR3 CR0 affine_loop ;;
{% endif %}
{% if s0_n % 128 %}
affine_tail:
    {{affine(tail)}}
{% endif %}
    SET LR12 LR5 ; INC LR13 1 ;;
    BLT.S LR13 {{cr.s0_m}} row ;;
    HALT ;;
