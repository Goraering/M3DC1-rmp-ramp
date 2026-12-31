!==============================================================================
! 3D diffusion Test
! ~~~~~~~~~~~~
! This is a test case which initializes a 2-dimensional equilibrium
! With a 3-dimensional initial perturbation
!==============================================================================
module threed_diffusion_test

  real, private :: kx, kz

contains

subroutine threed_diffusion_test_init()
  use math
  use basic
  use arrays
  use mesh_mod

  implicit none

  integer :: l, numnodes, icounter_tt
  real :: x, phi, z, x1, x2, z1, z2
  real :: phi0, x0, z0

  call get_bounding_box(x1, z1, x2, z2)
  kx = pi/(x2-x1)
  kz = pi/(z2-z1)

#ifdef USE3D
  phi0 = pi
#else
  phi0 = 0
#endif
  z0 = (z1 + z2)/2.
  x0 = (x1 + 2.*x2)/3.

  numnodes = owned_nodes()
  do icounter_tt=1,numnodes
     l = nodes_owned(icounter_tt)
     call get_node_pos(l, x, phi, z)

     call get_local_vals(l)

     call threed_diffusion_test_equ(x-x1, phi, z-z1)
     call threed_diffusion_test_per(x-x0, phi-phi0, z-z0)

     call set_local_vals(l)
  enddo
end subroutine threed_diffusion_test_init

subroutine threed_diffusion_test_equ(x, phi, z)
  use basic
  use arrays

  implicit none

  real, intent(in) :: x, phi, z

  psi0_l(1) = bx0*sin(kx*x)*sin(kz*z)
  psi0_l(2) = bx0*cos(kx*x)*sin(kz*z)*kx
  psi0_l(3) = bx0*sin(kx*x)*cos(kz*z)*kz
  psi0_l(4) =-bx0*sin(kx*x)*sin(kz*z)*kx**2
  psi0_l(5) = bx0*cos(kx*x)*cos(kz*z)*kx*kz
  psi0_l(6) =-bx0*sin(kx*x)*sin(kz*z)*kz**2

  call constant_field(bz0_l, bzero)
  call constant_field(den0_l, 1.)
  call constant_field(p0_l, p0)
  call constant_field(pe0_l, p0-pi0)

end subroutine threed_diffusion_test_equ


subroutine threed_diffusion_test_per(x, phi, z)
  use basic
  use arrays

  implicit none

  real, intent(in) :: x, phi, z
  real :: ex

  ex = eps*exp(-(rzero*phi/ln)**2-(x/ln)**2-(z/ln)**2)

  p1_l(1) = ex
  p1_l(2) = -2.*ex*x/ln**2
  p1_l(3) = -2.*ex*z/ln**2
  p1_l(4) = 4.*ex*x**2/ln**4 - 2.*ex*ln**2
  p1_l(5) = 4.*ex*x*z/ln**4
  p1_l(6) = 4.*ex*z**2/ln**4 - 2.*ex*ln**2
#ifdef USE3D
  p1_l(7:12) = -2.*phi*p1_l(1:6)*(rzero/ln)**2
#endif

  if(idens.eq.1) den1_l = p1_l
  pe1_l = p1_l*pefac

end subroutine threed_diffusion_test_per


! Analytic initial data for benchmarks/split3d (itaylor=50).
! Evolution operators are deliberately unchanged.
subroutine split_benchmark_init()
  use math
  use basic
  use arrays
  use mesh_mod
  implicit none
  integer :: j, l
  real :: x, phi, z, x1, x2, z1, z2, kp
  vectype, dimension(dofs_per_node) :: e, ec, es, qc, lap, g

#ifndef USE3D
  if(myrank.eq.0) print *, 'itaylor=50 requires a real 3D build'
  call safestop(50)
#endif
  if(itor.ne.0 .or. numvar.ne.3 .or. ipres.ne.1 .or. &
       eqsubtract.ne.0 .or. linear.ne.0 .or. ntor.le.0) then
     if(myrank.eq.0) print *, 'itaylor=50: slab, numvar=3, ipres=1, linear=eqsubtract=0, ntor>0 required'
     call safestop(50)
  endif
  if(iwave.lt.0 .or. iwave.gt.6 .or. p0.le.pi0 .or. pi0.le.0.) then
     if(myrank.eq.0) print *, 'itaylor=50: iwave=0..6 and p0>pi0>0 required'
     call safestop(50)
  endif
  call get_bounding_box(x1,z1,x2,z2)
  kx = pi/(x2-x1)
  kz = pi/(z2-z1)
  kp = ntor/rzero
  if(myrank.eq.0) print *, 'split3d benchmark: iwave, kx, kz, kphi =', iwave,kx,kz,kp

  do j=1,owned_nodes()
     l = nodes_owned(j)
     call get_node_pos(l,x,phi,z)
     x = x-x1
     z = z-z1
     call get_local_vals(l)
     u0_l=0.; vz0_l=0.; chi0_l=0.; psi0_l=0.
     u1_l=0.; vz1_l=0.; chi1_l=0.; psi1_l=0.
     bz1_l=0.; p1_l=0.; pe1_l=0.; den1_l=0.
     g=0.
     call constant_field(bz0_l,bzero)
     call constant_field(den0_l,1.)
     call constant_field(p0_l,p0)
     call constant_field(pe0_l,p0-pi0)
     e = envelope(x,phi,z,1,0.,0.,.false.)
     ec = envelope(x,phi,z,1,kp,0.,.false.)
     es = envelope(x,phi,z,1,kp,-pi/2.,.false.)
     qc = envelope(x,phi,z,2,kp,0.,.false.)

     select case(iwave)
     case(0) ! Uniform stationary state.
     case(1) ! Exact Fourier heat decay; total pressure remains constant.
        call plane_wave2(pe1_l,x,phi,z,kx,kp,kz,eps,0.,0.,0.)
     case(2) ! Constant Te and Ti, nonuniform 3D n; requires istatic=1.
        if(istatic.ne.1) then
           if(myrank.eq.0) print *, 'benchmark iwave=2 requires istatic=1'
           call safestop(50)
        endif
        den1_l=eps*ec
        p1_l=p0*den1_l
        pe1_l=(p0-pi0)*den1_l
     case(3,6) ! Battery: psi reference (3), toroidal-field reference (6).
        den1_l=eps*e
        pe1_l=eps*ec
        if(iwave.eq.6) pe1_l=eps*qc
     case(4) ! Smooth, finite-amplitude, fully coupled 3D initial value problem.
        den1_l=eps*ec
        p1_l=eps*ec
        pe1_l=eps*qc
        psi1_l=eps*ec
        u1_l=eps*es
        vz1_l=eps*ec
        chi1_l=eps*es
     case(5) ! Nonzero f': continuum constraint F_phi = Laplacian(f').
        g=eps*ec
        lap=envelope(x,phi,z,1,kp,-pi/2.,.true.)
        bz1_l=eps*lap/kp
     end select
     ! For eqsubtract=0, initialize the COMPLETE thermodynamic state in
     ! field(0). initial_conditions computes T0=P0/n0 and T1=P1/n1
     ! separately; newpar later adds all field(0) variables to field(1).
     ! Splitting a pressure perturbation from its density here would give
     ! itemp=1 a different initial temperature.
     u0_l=u0_l+u1_l;       u1_l=0.
     vz0_l=vz0_l+vz1_l;    vz1_l=0.
     chi0_l=chi0_l+chi1_l;  chi1_l=0.
     psi0_l=psi0_l+psi1_l;  psi1_l=0.
     bz0_l=bz0_l+bz1_l;    bz1_l=0.
     p0_l=p0_l+p1_l;       p1_l=0.
     pe0_l=pe0_l+pe1_l;    pe1_l=0.
     den0_l=den0_l+den1_l;  den1_l=0.
     call set_local_vals(l)
     ! get/set_local_vals do not include bfp.
     bfp0_l=0.
     call set_node_data(bfp_field(0),l,bfp0_l)
     call set_node_data(bfp_field(1),l,g)
  enddo

contains

  function envelope(xp,yp,zp,mx,kp,phase,laplacian) result(val)
    ! sin(mx*kx*x)^2 sin(kz*z)^2 cos(kp*y+phase), all 12 C1 DOFs.
    real, intent(in) :: xp,yp,zp,kp,phase
    integer, intent(in) :: mx
    logical, intent(in) :: laplacian
    vectype, dimension(dofs_per_node) :: val,term
    real :: ax,az,coefficient
    integer :: ix,iz
    val=0.
    do ix=0,1
       do iz=0,1
          ax=2.*mx*kx*ix
          az=2.*kz*iz
          coefficient=0.25*(-1.)**(ix+iz)
          if(laplacian) coefficient=-coefficient*(ax*ax+az*az)
          call plane_wave2(term,xp,yp,zp,ax,kp,az,coefficient,pi/2.,phase,pi/2.)
          val=val+term
       enddo
    enddo
  end function envelope
end subroutine split_benchmark_init


end module threed_diffusion_test
